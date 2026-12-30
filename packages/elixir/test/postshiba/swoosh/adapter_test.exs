defmodule PostShiba.Swoosh.AdapterTest do
  use ExUnit.Case, async: true

  alias PostShiba.Swoosh.Adapter
  alias PostShiba.Swoosh.Mapper

  test "forwards the calendar provider option" do
    calendar = %{"method" => "REPLY", "content" => "BEGIN:VCALENDAR\nMETHOD:REPLY\nEND:VCALENDAR"}
    email = Swoosh.Email.new() |> Swoosh.Email.put_provider_option(:calendar, calendar)
    assert Mapper.to_payload(email)["calendar"] == calendar
  end

  test "maps to, from, subject, html, text, and attachments" do
    email =
      Swoosh.Email.new()
      |> Swoosh.Email.from({"PostShiba", "hello@mail.example.com"})
      |> Swoosh.Email.to("you@example.com")
      |> Swoosh.Email.cc("cc@example.com")
      |> Swoosh.Email.bcc(["bcc@example.com"])
      |> Swoosh.Email.reply_to({"Support", "hello@mail.example.com"})
      |> Swoosh.Email.subject("PostShiba test")
      |> Swoosh.Email.html_body("<p>hello from PostShiba</p>")
      |> Swoosh.Email.text_body("hello from PostShiba")
      |> Swoosh.Email.header("Message-ID", "<msg-1@mail.example.com>")
      |> Swoosh.Email.header("In-Reply-To", "<orig@mail.example.com>")
      |> Swoosh.Email.header("References", "<orig@mail.example.com>")
      |> Swoosh.Email.header("X-Campaign", "cmp_123")
      |> Swoosh.Email.header("X-Capsule-Unique-Args", ~s({"campaign_id":"cmp_123","site":"docs"}))
      |> Swoosh.Email.attachment(%Swoosh.Attachment{
        filename: "photo.png",
        content_type: "image/png",
        data: "abc"
      })

    assert Mapper.to_payload(email) == %{
             "from" => "PostShiba <hello@mail.example.com>",
             "to" => ["you@example.com"],
             "cc" => ["cc@example.com"],
             "bcc" => ["bcc@example.com"],
             "reply_to" => "Support <hello@mail.example.com>",
             "subject" => "PostShiba test",
             "html" => "<p>hello from PostShiba</p>",
             "text" => "hello from PostShiba",
             "headers" => %{
               "Message-ID" => "<msg-1@mail.example.com>",
               "In-Reply-To" => "<orig@mail.example.com>",
               "References" => "<orig@mail.example.com>",
               "X-Campaign" => "cmp_123"
             },
             "unique_args" => %{"campaign_id" => "cmp_123", "site" => "docs"},
             "attachments" => [
               %{
                 "filename" => "photo.png",
                 "content_type" => "image/png",
                 "content" => Base.encode64("abc")
               }
             ]
           }
  end

  test "deliver sends the mapped payload through emails.send" do
    bypass = Bypass.open()
    client = PostShiba.new("sk_test", "http://127.0.0.1:#{bypass.port}", "KjkAJW")

    Bypass.expect(bypass, "POST", "/api/v1/emails", fn conn ->
      body =
        conn
        |> Plug.Conn.read_body()
        |> elem(1)
        |> Jason.decode!()

      assert body["from"] == "hello@mail.example.com"
      assert body["to"] == ["you@example.com"]
      assert body["subject"] == "PostShiba test"
      assert body["html"] == "<p>hello</p>"
      assert body["text"] == "hello"
      assert hd(body["attachments"])["filename"] == "photo.png"

      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.resp(200, Jason.encode!(%{"queued" => true}))
    end)

    email =
      Swoosh.Email.new()
      |> Swoosh.Email.from("hello@mail.example.com")
      |> Swoosh.Email.to("you@example.com")
      |> Swoosh.Email.subject("PostShiba test")
      |> Swoosh.Email.html_body("<p>hello</p>")
      |> Swoosh.Email.text_body("hello")
      |> Swoosh.Email.attachment(%Swoosh.Attachment{
        filename: "photo.png",
        content_type: "image/png",
        data: "abc"
      })

    assert {:ok, %{"queued" => true}} = Adapter.deliver(email, client: client)
  end
end
