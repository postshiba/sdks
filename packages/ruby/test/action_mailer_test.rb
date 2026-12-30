# frozen_string_literal: true

require "test_helper"
require "action_mailer"
require "mail"
require "base64"
require "postshiba/action_mailer"

class ActionMailerTest < Minitest::Test
  include FixtureHelper

  def test_preserves_calendar_alternative_alongside_files
    content = "BEGIN:VCALENDAR\r\nMETHOD:REQUEST\r\nEND:VCALENDAR\r\n"
    mail = Mail.new(from: "hello@example.com", to: "you@example.com")
    alternatives = Mail::Part.new(content_type: "multipart/alternative")
    alternatives.add_part(Mail::Part.new(content_type: "text/plain", body: "Meeting"))
    alternatives.add_part(Mail::Part.new(content_type: "text/calendar; method=REQUEST", body: content))
    mail.add_part(alternatives)
    mail.attachments["other.ics"] = {mime_type: "text/calendar", content: content}
    captured = nil
    stub_request(:post, "https://app.postshiba.com/api/v1/emails")
      .with { |req| captured = JSON.parse(req.body) }
      .to_return(status: 201, body: fixture_json("email_send_response"))

    PostShiba::ActionMailer::DeliveryMethod.new(api_key: "mail-key").deliver!(mail)
    assert_equal "REQUEST", captured.dig("calendar", "method")
    assert_equal content.delete("\r"), captured.dig("calendar", "content").delete("\r")
    assert_equal "Meeting", captured["text"]
    assert_equal ["other.ics"], captured["attachments"].map { |file| file["filename"] }
  end

  def test_calendar_only_uses_the_icalendar_method_when_mime_omits_it
    mail = Mail.new(from: "hello@example.com", to: "you@example.com")
    mail.content_type = "text/calendar; charset=UTF-8"
    mail.body = "BEGIN:VCALENDAR\nMETHOD:CANCEL\nEND:VCALENDAR\n"
    captured = nil
    stub_request(:post, "https://app.postshiba.com/api/v1/emails")
      .with { |req| captured = JSON.parse(req.body) }
      .to_return(status: 201, body: fixture_json("email_send_response"))
    PostShiba::ActionMailer::DeliveryMethod.new(api_key: "mail-key").deliver!(mail)
    assert_equal "CANCEL", captured.dig("calendar", "method")
    refute captured.key?("text")
  end

  def test_rejects_multiple_calendar_bodies_before_sending
    mail = Mail.new(from: "hello@example.com", to: "you@example.com")
    2.times { mail.add_part(Mail::Part.new(content_type: "text/calendar", body: "invite")) }
    assert_raises(ArgumentError) do
      PostShiba::ActionMailer::DeliveryMethod.new(api_key: "mail-key").deliver!(mail)
    end
  end

  def setup
    @png = Base64.decode64(fixture("email_send_request").dig("attachments", 0, "content"))
  end

  def test_maps_mail_fields_to_send_email
    captured = nil
    stub_request(:post, "https://app.postshiba.com/api/v1/emails")
      .with { |req|
        captured = JSON.parse(req.body)
        req.headers["Authorization"] == "Bearer mail-key"
      }
      .to_return(status: 200, body: fixture_json("email_send_response"), headers: {"Content-Type" => "application/json"})

    mail = Mail.new
    mail.from = "hello@mail.example.com"
    mail.to = "you@example.com"
    mail.subject = "PostShiba test"
    mail.text_part = Mail::Part.new do
      body "hello from PostShiba"
    end
    mail.html_part = Mail::Part.new do
      content_type "text/html; charset=UTF-8"
      body "<p>hello from PostShiba</p>"
    end
    mail.attachments["photo.png"] = {mime_type: "image/png", content: @png}

    delivery = PostShiba::ActionMailer::DeliveryMethod.new(api_key: "mail-key")
    result = delivery.deliver!(mail)

    assert_equal fixture("email_send_response"), result
    assert_equal "hello@mail.example.com", captured["from"]
    assert_equal ["you@example.com"], captured["to"]
    assert_equal "PostShiba test", captured["subject"]
    assert_equal "hello from PostShiba", captured["text"]
    assert_equal "<p>hello from PostShiba</p>", captured["html"]
    assert_equal 1, captured["attachments"].length
    assert_equal "photo.png", captured["attachments"][0]["filename"]
    assert_equal "image/png", captured["attachments"][0]["content_type"]
    assert_equal fixture("email_send_request").dig("attachments", 0, "content"), captured["attachments"][0]["content"]
  end

  def test_delivery_method_registered
    assert ActionMailer::Base.delivery_methods.key?(:postshiba)
    assert_equal PostShiba::ActionMailer::DeliveryMethod, ActionMailer::Base.delivery_methods[:postshiba]
  end

  def test_action_mailer_base_settings
    captured = nil
    stub_request(:post, "https://custom.mail.test/api/v1/emails")
      .with { |req|
        captured = JSON.parse(req.body)
        req.headers["Authorization"] == "Bearer settings-key"
      }
      .to_return(status: 200, body: fixture_json("email_send_response"), headers: {"Content-Type" => "application/json"})

    mailer_class = Class.new(ActionMailer::Base) do
      self.delivery_method = :postshiba
      self.postshiba_settings = {api_key: "settings-key", base_url: "https://custom.mail.test"}
      self.perform_deliveries = true
      self.raise_delivery_errors = true

      def hello
        attachments["photo.png"] = {mime_type: "image/png", content: "x"}
        mail(from: "hello@mail.example.com", to: "you@example.com", subject: "PostShiba test") do |format|
          format.text { "hello from PostShiba" }
          format.html { "<p>hello from PostShiba</p>" }
        end
      end
    end

    mailer_class.hello.deliver_now
    assert_equal "hello@mail.example.com", captured["from"]
    assert_equal ["you@example.com"], captured["to"]
    assert_equal "PostShiba test", captured["subject"]
    assert_equal "hello from PostShiba", captured["text"]
    assert_equal "<p>hello from PostShiba</p>", captured["html"]
    assert_equal "photo.png", captured["attachments"][0]["filename"]
  end

  def test_settings_cluster_id_sets_http_header
    captured_headers = nil
    captured_body = nil
    stub_request(:post, "https://app.postshiba.com/api/v1/emails")
      .with { |req|
        captured_headers = req.headers
        captured_body = JSON.parse(req.body)
        true
      }
      .to_return(status: 200, body: fixture_json("email_send_response"), headers: {"Content-Type" => "application/json"})

    mail = Mail.new
    mail.from = "hello@mail.example.com"
    mail.to = "you@example.com"
    mail.subject = "PostShiba test"
    mail.body = "hello from PostShiba"

    delivery = PostShiba::ActionMailer::DeliveryMethod.new(api_key: "mail-key", cluster_id: "NmQpXr")
    delivery.deliver!(mail)

    assert_equal "NmQpXr", captured_headers["X-Capsule-Cluster-Id"]
    refute captured_body.key?("X-Capsule-Cluster-Id")
    refute((captured_body["headers"] || {}).key?("X-Capsule-Cluster-Id"))
  end

  def test_mail_header_sets_http_header_and_wins_over_settings
    captured_headers = nil
    captured_body = nil
    stub_request(:post, "https://app.postshiba.com/api/v1/emails")
      .with { |req|
        captured_headers = req.headers
        captured_body = JSON.parse(req.body)
        true
      }
      .to_return(status: 200, body: fixture_json("email_send_response"), headers: {"Content-Type" => "application/json"})

    mail = Mail.new
    mail.from = "hello@mail.example.com"
    mail.to = "you@example.com"
    mail.subject = "PostShiba test"
    mail.body = "hello from PostShiba"
    mail["X-Capsule-Cluster-Id"] = "NmQpXr"

    delivery = PostShiba::ActionMailer::DeliveryMethod.new(api_key: "mail-key", cluster_id: "ZzYyXx")
    delivery.deliver!(mail)

    assert_equal "NmQpXr", captured_headers["X-Capsule-Cluster-Id"]
    refute captured_body.key?("X-Capsule-Cluster-Id")
    refute((captured_body["headers"] || {}).key?("X-Capsule-Cluster-Id"))
  end

  def test_maps_display_name_reply_to_headers_and_unique_args
    captured = nil
    stub_request(:post, "https://app.postshiba.com/api/v1/emails")
      .with { |req|
        captured = JSON.parse(req.body)
        true
      }
      .to_return(status: 200, body: fixture_json("email_send_response"), headers: {"Content-Type" => "application/json"})

    mail = Mail.new
    mail.from = "PostShiba <hello@mail.example.com>"
    mail.to = "you@example.com"
    mail.cc = "cc@example.com"
    mail.bcc = "bcc@example.com"
    mail.reply_to = "Support <hello@mail.example.com>"
    mail.subject = "PostShiba test"
    mail.body = "hello from PostShiba"
    mail["Message-ID"] = "<msg-1@mail.example.com>"
    mail["In-Reply-To"] = "<orig@mail.example.com>"
    mail["References"] = "<orig@mail.example.com>"
    mail["X-Campaign"] = "cmp_123"
    mail["X-Capsule-Unique-Args"] = '{"campaign_id":"cmp_123","site":"docs"}'

    PostShiba::ActionMailer::DeliveryMethod.new(api_key: "mail-key").deliver!(mail)

    assert_equal "PostShiba <hello@mail.example.com>", captured["from"]
    assert_equal "Support <hello@mail.example.com>", captured["reply_to"]
    assert_equal ["cc@example.com"], captured["cc"]
    assert_equal ["bcc@example.com"], captured["bcc"]
    headers = captured["headers"] || {}
    assert_equal "<msg-1@mail.example.com>", headers["Message-ID"]
    assert_equal "<orig@mail.example.com>", headers["In-Reply-To"]
    assert_equal "<orig@mail.example.com>", headers["References"]
    assert_equal "cmp_123", headers["X-Campaign"]
    refute headers.key?("X-Capsule-Unique-Args")
    refute headers.key?("X-Capsule-Cluster-Id")
    assert_equal({"campaign_id" => "cmp_123", "site" => "docs"}, captured["unique_args"])
  end
end
