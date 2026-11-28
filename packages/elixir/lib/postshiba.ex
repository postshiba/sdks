defmodule PostShiba do
  @moduledoc """
  HTTP client for the PostShiba API.
  """

  alias PostShiba.Error

  @default_base_url "https://app.postshiba.com"

  defstruct api_key: nil, base_url: @default_base_url, team_id: nil

  @type t :: %__MODULE__{
          api_key: String.t(),
          base_url: String.t(),
          team_id: String.t() | nil
        }

  @doc """
  Builds a client. `team_id` is required for team-scoped paths.
  """
  def new(api_key, base_url \\ nil, team_id \\ nil) do
    %__MODULE__{
      api_key: api_key,
      base_url: normalize_base_url(base_url),
      team_id: team_id
    }
  end

  def require_team_id(%__MODULE__{team_id: team_id}) when team_id in [nil, ""] do
    raise Error, error: "missing_team_id", field: "team_id", message: "team_id is required"
  end

  def require_team_id(%__MODULE__{team_id: team_id}), do: team_id

  def request(%__MODULE__{} = client, method, path, opts \\ []) do
    headers =
      [
        {"authorization", "Bearer #{client.api_key}"},
        {"accept", "application/json"}
      ] ++ Keyword.get(opts, :headers, [])

    req_opts = [
      method: method,
      url: client.base_url <> path,
      headers: headers,
      retry: false
    ]

    req_opts =
      case query_params(Keyword.get(opts, :query, [])) do
        [] -> req_opts
        params -> Keyword.put(req_opts, :params, params)
      end

    req_opts =
      case Keyword.get(opts, :body) do
        nil -> req_opts
        body -> Keyword.merge(req_opts, json: body)
      end

    req_opts =
      if opts[:binary] do
        Keyword.put(req_opts, :decode_body, false)
      else
        req_opts
      end

    case Req.request(req_opts) do
      {:ok, %{status: status, body: body}} when status in 200..299 ->
        if opts[:binary], do: body, else: decode_ok(body)

      {:ok, %{body: body}} ->
        raise decode_error(body)

      {:error, exception} ->
        raise exception
    end
  end

  defp query_params(query) do
    query
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Enum.map(fn {key, value} -> {to_string(key), to_string(value)} end)
  end

  defp normalize_base_url(nil), do: @default_base_url

  defp normalize_base_url(base_url) do
    String.trim_trailing(base_url, "/")
  end

  defp decode_ok(""), do: %{}
  defp decode_ok(body) when is_map(body) or is_list(body), do: body

  defp decode_ok(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, decoded} -> decoded
      {:error, _} -> body
    end
  end

  defp decode_ok(body), do: body

  defp decode_error(body) when is_map(body) do
    %Error{
      error: body["error"],
      field: body["field"],
      message: body["message"]
    }
  end

  defp decode_error(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, decoded} when is_map(decoded) -> decode_error(decoded)
      _ -> %Error{error: "error", field: nil, message: body}
    end
  end

  defp decode_error(_body) do
    %Error{error: "error", field: nil, message: "request failed"}
  end

  defmodule Users do
    def me(client), do: PostShiba.request(client, :get, "/api/v1/users/me")
  end

  defmodule Emails do
    def send(client, body, opts \\ []) do
      headers =
        case Keyword.get(opts, :cluster_id) do
          nil -> []
          "" -> []
          id -> [{"X-Capsule-Cluster-Id", to_string(id)}]
        end

      PostShiba.request(client, :post, "/api/v1/emails", body: body, headers: headers)
    end

    def send_on_cluster(client, cluster_id, body, opts \\ []) do
      payload =
        if opts[:sandbox] do
          Map.put(body, "sandbox", true)
        else
          body
        end

      headers =
        case opts[:idempotency_key] do
          nil -> []
          key -> [{"Idempotency-Key", key}]
        end

      path = "/api/v1/teams/#{PostShiba.require_team_id(client)}/clusters/#{cluster_id}/sends"
      PostShiba.request(client, :post, path, body: payload, headers: headers)
    end

    def send_bulk(client, body, opts \\ []) do
      headers =
        case Keyword.get(opts, :cluster_id) do
          nil -> []
          "" -> []
          id -> [{"X-Capsule-Cluster-Id", to_string(id)}]
        end

      PostShiba.request(client, :post, "/api/v1/emails/bulk", body: body, headers: headers)
    end

    def list_bulk(client, opts \\ []) do
      PostShiba.request(client, :get, "/api/v1/emails/bulk",
        query: Keyword.take(opts, [:reference])
      )
    end

    def get_bulk(client, id), do: PostShiba.request(client, :get, "/api/v1/emails/bulk/#{id}")
  end

  defmodule Clusters do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/clusters"
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/clusters/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/clusters",
        body: body
      )
    end

    def update(client, id, body) do
      PostShiba.request(client, :patch, "/api/v1/clusters/#{id}", body: body)
    end

    def suspend(client, id),
      do: PostShiba.request(client, :post, "/api/v1/clusters/#{id}/suspend")

    def resume(client, id), do: PostShiba.request(client, :post, "/api/v1/clusters/#{id}/resume")
    def delete(client, id), do: PostShiba.request(client, :delete, "/api/v1/clusters/#{id}")

    def boost(client, id, body) do
      PostShiba.request(client, :post, "/api/v1/clusters/#{id}/boost", body: body)
    end

    def extend_boost(client, id, body) do
      PostShiba.request(client, :post, "/api/v1/clusters/#{id}/extend_boost", body: body)
    end

    def cancel_boost(client, id) do
      PostShiba.request(client, :post, "/api/v1/clusters/#{id}/cancel_boost")
    end

    def reactivate(client, id) do
      PostShiba.request(client, :post, "/api/v1/clusters/#{id}/reactivate")
    end

    def set_auto_boost(client, id, body) do
      PostShiba.request(client, :patch, "/api/v1/clusters/#{id}/auto_boost", body: body)
    end
  end

  defmodule Network do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/network"
      )
    end

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/network",
        body: body
      )
    end

    def assign(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/network/assign",
        body: body
      )
    end

    def unassign(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/network/unassign",
        body: body
      )
    end

    def switch(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/network/switch",
        body: body
      )
    end

    def release(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/network/release",
        body: body
      )
    end

    def warmup(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/network/warmup",
        body: body
      )
    end
  end

  defmodule IpPools do
    def list(client, opts \\ []) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/ip_pools",
        query: Keyword.take(opts, [:classification])
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/ip_pools/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/ip_pools",
        body: body
      )
    end

    def update(client, id, body) do
      PostShiba.request(client, :patch, "/api/v1/ip_pools/#{id}", body: body)
    end

    def delete(client, id), do: PostShiba.request(client, :delete, "/api/v1/ip_pools/#{id}")

    def add_ip(client, id, body) do
      PostShiba.request(client, :post, "/api/v1/ip_pools/#{id}/add_ip", body: body)
    end

    def remove_ip(client, id, body) do
      PostShiba.request(client, :post, "/api/v1/ip_pools/#{id}/remove_ip", body: body)
    end

    def attach(client, id, body) do
      PostShiba.request(client, :post, "/api/v1/ip_pools/#{id}/attach", body: body)
    end

    def detach(client, id, body) do
      PostShiba.request(client, :post, "/api/v1/ip_pools/#{id}/detach", body: body)
    end
  end

  defmodule SendingDomains do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/sending_domains"
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/sending_domains/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/sending_domains",
        body: body
      )
    end

    def update(client, id, body) do
      PostShiba.request(client, :patch, "/api/v1/sending_domains/#{id}", body: body)
    end

    def refresh(client, id) do
      PostShiba.request(client, :post, "/api/v1/sending_domains/#{id}/refresh")
    end

    def verify(client, id) do
      PostShiba.request(client, :post, "/api/v1/sending_domains/#{id}/verify")
    end

    def suspend(client, id) do
      PostShiba.request(client, :post, "/api/v1/sending_domains/#{id}/suspend")
    end

    def resume(client, id) do
      PostShiba.request(client, :post, "/api/v1/sending_domains/#{id}/resume")
    end

    def make_primary(client, id) do
      PostShiba.request(client, :post, "/api/v1/sending_domains/#{id}/make_primary")
    end

    def delete(client, id),
      do: PostShiba.request(client, :delete, "/api/v1/sending_domains/#{id}")

    def flush_queue(client, id) do
      PostShiba.request(client, :post, "/api/v1/sending_domains/#{id}/flush_queue")
    end

    def move(client, id, body) do
      PostShiba.request(client, :post, "/api/v1/sending_domains/#{id}/move", body: body)
    end

    def can_i_send_this(client, id) do
      PostShiba.request(client, :post, "/api/v1/sending_domains/#{id}/can_i_send_this")
    end

    def can_i_send_this_result(client, id, token) do
      PostShiba.request(client, :get, "/api/v1/sending_domains/#{id}/can_i_send_this",
        query: [token: token]
      )
    end
  end

  defmodule Tenants do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/tenants"
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/tenants/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/tenants",
        body: body
      )
    end

    def delete(client, id), do: PostShiba.request(client, :delete, "/api/v1/tenants/#{id}")

    def update(client, id, body) do
      PostShiba.request(client, :patch, "/api/v1/tenants/#{id}", body: body)
    end

    def suspend(client, id), do: PostShiba.request(client, :post, "/api/v1/tenants/#{id}/suspend")
    def resume(client, id), do: PostShiba.request(client, :post, "/api/v1/tenants/#{id}/resume")
  end

  defmodule Inboxes do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/inboxes"
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/inboxes/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/inboxes",
        body: body
      )
    end

    def verify(client, id), do: PostShiba.request(client, :post, "/api/v1/inboxes/#{id}/verify")
    def delete(client, id), do: PostShiba.request(client, :delete, "/api/v1/inboxes/#{id}")

    def update(client, id, body) do
      PostShiba.request(client, :patch, "/api/v1/inboxes/#{id}", body: body)
    end
  end

  defmodule Messages do
    def list(client, inbox_id) do
      PostShiba.request(client, :get, "/api/v1/inboxes/#{inbox_id}/inbound_messages")
    end

    def get(client, inbox_id, id) do
      PostShiba.request(client, :get, "/api/v1/inboxes/#{inbox_id}/inbound_messages/#{id}")
    end

    def download_attachment(client, inbox_id, id, index) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/inboxes/#{inbox_id}/inbound_messages/#{id}/attachments/#{index}",
        binary: true
      )
    end
  end

  defmodule Events do
    def list_team(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/message_events"
      )
    end

    def list(client, cluster_id) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/clusters/#{cluster_id}/message_events"
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/message_events/#{id}")
  end

  defmodule SmtpCredentials do
    def create(client, cluster_id, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/clusters/#{cluster_id}/smtp_credentials",
        body: body
      )
    end

    def delete(client, cluster_id, id) do
      PostShiba.request(
        client,
        :delete,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/clusters/#{cluster_id}/smtp_credentials/#{id}"
      )
    end

    def enable(client, cluster_id, id) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/clusters/#{cluster_id}/smtp_credentials/#{id}/enable"
      )
    end
  end

  defmodule Webhooks do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/webhook_endpoints"
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/webhook_endpoints/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/webhook_endpoints",
        body: body
      )
    end

    def update(client, id, body) do
      PostShiba.request(client, :patch, "/api/v1/webhook_endpoints/#{id}", body: body)
    end

    def delete(client, id),
      do: PostShiba.request(client, :delete, "/api/v1/webhook_endpoints/#{id}")

    def send_test(client, id) do
      PostShiba.request(client, :post, "/api/v1/webhook_endpoints/#{id}/send_test")
    end

    def verify(raw_body, timestamp, signature, secret) do
      given = signature |> to_string() |> String.replace_prefix("sha256=", "")

      expected =
        :crypto.mac(:hmac, :sha256, to_string(secret), "#{timestamp}.#{raw_body}")
        |> Base.encode16(case: :lower)

      secure_compare(expected, given)
    end

    defp secure_compare(left, right) when byte_size(left) == byte_size(right) do
      :crypto.hash_equals(left, right)
    end

    defp secure_compare(_left, _right), do: false
  end

  defmodule Templates do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/templates"
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/templates/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/templates",
        body: body
      )
    end

    def update(client, id, body) do
      PostShiba.request(client, :patch, "/api/v1/templates/#{id}", body: body)
    end

    def publish(client, id) do
      PostShiba.request(client, :post, "/api/v1/templates/#{id}/publish")
    end

    def duplicate(client, id) do
      PostShiba.request(client, :post, "/api/v1/templates/#{id}/duplicate")
    end

    def delete(client, id), do: PostShiba.request(client, :delete, "/api/v1/templates/#{id}")
  end

  defmodule Suppressions do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/suppressions"
      )
    end

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/suppressions",
        body: body
      )
    end

    def import(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/suppressions/import",
        body: body
      )
    end

    def delete(client, id), do: PostShiba.request(client, :delete, "/api/v1/suppressions/#{id}")

    def bulk_delete(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/suppressions/bulk_delete",
        body: body
      )
    end
  end

  defmodule Firewall do
    def get(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/firewall"
      )
    end

    def update(client, body) do
      PostShiba.request(
        client,
        :patch,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/firewall",
        body: body
      )
    end

    def add_entry(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/firewall_entries",
        body: body
      )
    end

    def delete_entry(client, id) do
      PostShiba.request(client, :delete, "/api/v1/firewall_entries/#{id}")
    end
  end

  defmodule OutboundMessages do
    def list(client, opts \\ []) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/outbound_messages",
        query: Keyword.take(opts, [:q, :before, :limit])
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/outbound_messages/#{id}")

    def raw(client, id) do
      PostShiba.request(client, :get, "/api/v1/outbound_messages/#{id}/raw", binary: true)
    end

    def download_attachment(client, id, index) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/outbound_messages/#{id}/attachments/#{index}",
        binary: true
      )
    end
  end

  defmodule OutboundRetention do
    def get(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/outbound_retention"
      )
    end

    def update(client, body) do
      PostShiba.request(
        client,
        :patch,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/outbound_retention",
        body: body
      )
    end
  end

  defmodule DkimSigning do
    def get(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/dkim_signing"
      )
    end

    def update(client, body) do
      PostShiba.request(
        client,
        :patch,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/dkim_signing",
        body: body
      )
    end
  end

  defmodule Recipients do
    def get(client, email) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/recipients",
        query: [email: email]
      )
    end
  end

  defmodule Analytics do
    @query_keys [
      :since,
      :until,
      :dimension,
      :min_processed,
      :compare,
      :compare_since,
      :compare_until
    ]

    def get(client, opts \\ []) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/analytics",
        query: Keyword.take(opts, @query_keys)
      )
    end
  end

  defmodule Status do
    def get(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/status"
      )
    end
  end

  defmodule PlannedSends do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/planned_sends"
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/planned_sends/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/planned_sends",
        body: body
      )
    end

    def cancel(client, id), do: PostShiba.request(client, :delete, "/api/v1/planned_sends/#{id}")
  end

  defmodule SupportTickets do
    def list(client, opts \\ []) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/support_tickets",
        query: Keyword.take(opts, [:all])
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/support_tickets/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/support_tickets",
        body: body
      )
    end

    def reply(client, id, body) do
      PostShiba.request(client, :post, "/api/v1/support_tickets/#{id}/reply", body: body)
    end
  end

  defmodule ShieldSites do
    def list(client) do
      PostShiba.request(
        client,
        :get,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/shield_sites"
      )
    end

    def get(client, id), do: PostShiba.request(client, :get, "/api/v1/shield_sites/#{id}")

    def create(client, body) do
      PostShiba.request(
        client,
        :post,
        "/api/v1/teams/#{PostShiba.require_team_id(client)}/shield_sites",
        body: body
      )
    end

    def update(client, id, body) do
      PostShiba.request(client, :patch, "/api/v1/shield_sites/#{id}", body: body)
    end

    def rotate_secret(client, id) do
      PostShiba.request(client, :post, "/api/v1/shield_sites/#{id}/rotate_secret")
    end

    def delete(client, id), do: PostShiba.request(client, :delete, "/api/v1/shield_sites/#{id}")
  end
end
