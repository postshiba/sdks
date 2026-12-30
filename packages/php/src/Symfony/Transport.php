<?php

namespace PostShiba\Symfony;

use PostShiba\Mail;
use PostShiba\PostShiba;
use Symfony\Component\Mailer\SentMessage;
use Symfony\Component\Mailer\Transport\AbstractTransport;
use Symfony\Component\Mime\Address;
use Symfony\Component\Mime\Email;
use Symfony\Component\Mime\Header\HeaderInterface;
use Symfony\Component\Mime\Message;
use Symfony\Component\Mime\MessageConverter;
use Symfony\Component\Mime\Part\AbstractMultipartPart;
use Symfony\Component\Mime\Part\AbstractPart;
use Symfony\Component\Mime\Part\DataPart;
use Symfony\Component\Mime\Part\TextPart;

class Transport extends AbstractTransport
{
    private const DROP_HEADERS = [
        'bcc',
        'cc',
        'connection',
        'content-length',
        'content-transfer-encoding',
        'content-type',
        'date',
        'feedback-id',
        'from',
        'host',
        'idempotency-key',
        'keep-alive',
        'mime-version',
        'proxy-authenticate',
        'proxy-authorization',
        'received',
        'reply-to',
        'return-path',
        'sender',
        'subject',
        'te',
        'to',
        'trailer',
        'trailers',
        'transfer-encoding',
        'upgrade',
        'x-capsule-cluster-id',
        'x-capsule-unique-args',
        'x-complaints-to',
        'x-mailer',
        'x-report-abuse',
    ];

    public function __construct(private PostShiba $client, private ?string $cluster = null)
    {
        parent::__construct();
    }

    protected function doSend(SentMessage $message): void
    {
        $email = $message->getOriginalMessage();
        $payload = self::map($email);
        $key = $email->getHeaders()->get('Idempotency-Key')?->getBodyAsString();

        $response = $this->cluster
            ? $this->client->emails->sendOnCluster($this->cluster, $payload, $key)
            : $this->client->emails->send($payload);

        if (is_array($response) && is_string($response['message_id'] ?? null) && $response['message_id'] !== '') {
            $message->setMessageId($response['message_id']);
        }

        if ($suppressed = $response['suppressed'] ?? null) {
            $email->getHeaders()->addTextHeader('X-PostShiba-Suppressed', implode(', ', $suppressed));
        }
    }

    /** @return array<string, mixed> */
    public static function map(Message $email): array
    {
        $parts = [];
        $body = $email->getBody();
        if ($body !== null) {
            self::collectParts($body, $parts);
        }
        if (!isset($parts['calendar'])) {
            $parts = [];
            $email = MessageConverter::toEmail($email);
        } elseif (!$email instanceof Email) {
            // Symfony's converter only accepts plain + HTML alternatives.
            $email = new Email($email->getHeaders(), $body);
        }
        $files = $email->getAttachments();
        foreach ($parts['files'] ?? [] as $file) {
            if (!in_array($file, $files, true)) {
                $files[] = $file;
            }
        }
        $attachments = [];
        foreach ($files as $part) {
            $attachments[] = [
                'filename' => $part->getFilename() ?: 'attachment',
                'content_type' => $part->getMediaType().'/'.$part->getMediaSubtype(),
                'content' => base64_encode($part->getBody()),
            ];
        }

        return Mail::payload([
            'from' => self::named(self::firstAddress($email->getFrom())),
            'to' => self::addresses($email->getTo()),
            'cc' => self::addresses($email->getCc()),
            'bcc' => self::addresses($email->getBcc()),
            'reply_to' => self::named(self::firstAddress($email->getReplyTo())),
            'subject' => (string) $email->getSubject(),
            'text' => $email->getTextBody() ?? ($parts['plain'] ?? null)?->getBody(),
            'html' => $email->getHtmlBody() ?? ($parts['html'] ?? null)?->getBody(),
            'calendar' => $parts['calendar'] ?? null,
            'attachments' => $attachments,
            'headers' => self::extraHeaders($email),
            'unique_args' => self::uniqueArgs($email),
        ]);
    }

    private static function collectParts(AbstractPart $part, array &$parts): void
    {
        if ($part instanceof AbstractMultipartPart) {
            foreach ($part->getParts() as $child) {
                self::collectParts($child, $parts);
            }
            return;
        }
        if ($part instanceof DataPart) {
            $parts['files'][] = $part;
            return;
        }
        if (!$part instanceof TextPart || $part->getDisposition() === 'attachment') {
            return;
        }
        // Email::setBody() can supply an explicit MIME tree without setting the text/html getters.
        $type = $part->getMediaSubtype();
        if ($type === 'plain' || $type === 'html') {
            $parts[$type] ??= $part;
        } elseif ($type === 'calendar') {
            if (isset($parts['calendar'])) {
                throw new \InvalidArgumentException('Only one calendar body is supported');
            }
            $content = $part->getBody();
            $method = $part->getPreparedHeaders()->getHeaderParameter('Content-Type', 'method');
            if (!$method && preg_match('/^METHOD:([a-z]+)\r?$/im', $content, $matches)) {
                $method = $matches[1];
            }
            $parts['calendar'] = ['method' => strtoupper((string) $method), 'content' => $content];
        }
    }

    public function __toString(): string
    {
        return 'postshiba';
    }

    /**
     * @param Address[] $addresses
     */
    private static function firstAddress(array $addresses): ?Address
    {
        return $addresses === [] ? null : $addresses[0];
    }

    private static function named(?Address $address): string
    {
        if ($address === null) {
            return '';
        }

        return Mail::address($address->getAddress(), $address->getName());
    }

    /**
     * @param Address[] $addresses
     * @return list<string>
     */
    private static function addresses(array $addresses): array
    {
        return array_values(array_map(static fn (Address $a) => $a->getAddress(), $addresses));
    }

    /**
     * @return array<string, string>
     */
    private static function extraHeaders(Email $email): array
    {
        $out = [];
        foreach ($email->getHeaders()->all() as $header) {
            if (!$header instanceof HeaderInterface) {
                continue;
            }
            $name = $header->getName();
            if (in_array(strtolower($name), self::DROP_HEADERS, true)) {
                continue;
            }
            $value = trim($header->getBodyAsString());
            if ($value === '') {
                continue;
            }
            $out[$name] = $value;
        }

        return $out;
    }

    /**
     * @return array<string, mixed>
     */
    private static function uniqueArgs(Email $email): array
    {
        $header = $email->getHeaders()->get('X-Capsule-Unique-Args');
        if ($header === null) {
            return [];
        }
        $decoded = json_decode(trim($header->getBodyAsString()), true);

        return is_array($decoded) ? $decoded : [];
    }
}
