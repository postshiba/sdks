using System.Net;
using System.Text.Json;
using Xunit;

namespace PostShiba.Tests;

public class CatalogTest
{
    [Fact]
    public async Task Emails_send_bulk_pins_cluster_without_idempotency_key()
    {
        using var harness = new Harness();
        harness.Handler.Respond = () => MockHandler.Json(HttpStatusCode.OK, Catalog.Text("bulk_send_accepted"));

        var result = await harness.Client.Emails.SendBulkAsync(Catalog.Json("bulk_send_request"), clusterId: "NmQpXr");

        Assert.Equal(HttpMethod.Post, harness.Handler.Method);
        Assert.Equal("https://api.example.test/api/v1/emails/bulk", harness.Handler.Uri!.ToString());
        Assert.Equal("NmQpXr", harness.Handler.ClusterId);
        Assert.Null(harness.Handler.IdempotencyKey);
        AssertJsonEqual(Catalog.Text("bulk_send_request"), harness.Handler.Body!);
        Assert.Equal("bLkSnD", result.GetProperty("id").GetString());
        Assert.Equal("accepted", result.GetProperty("status").GetString());
    }

    [Fact]
    public async Task Emails_send_bulk_without_cluster_omits_header()
    {
        using var harness = new Harness();
        harness.Handler.Respond = () => MockHandler.Json(HttpStatusCode.OK, Catalog.Text("bulk_send_accepted"));

        await harness.Client.Emails.SendBulkAsync(Catalog.Json("bulk_send_request"));

        Assert.Null(harness.Handler.ClusterId);
        Assert.Null(harness.Handler.IdempotencyKey);
    }

    [Fact]
    public async Task Optional_query_parameters_are_omitted_when_unset()
    {
        using var harness = new Harness();
        harness.Handler.Respond = () => MockHandler.Json(HttpStatusCode.OK, "[]");

        await harness.Client.Emails.ListBulkAsync();
        Assert.Equal("https://api.example.test/api/v1/emails/bulk", harness.Handler.Uri!.ToString());

        await harness.Client.IpPools.ListAsync();
        Assert.Equal("https://api.example.test/api/v1/teams/KjkAJW/ip_pools", harness.Handler.Uri!.ToString());

        await harness.Client.OutboundMessages.ListAsync(limit: 10);
        Assert.Equal("https://api.example.test/api/v1/teams/KjkAJW/outbound_messages?limit=10", harness.Handler.Uri!.ToString());

        await harness.Client.SupportTickets.ListAsync(all: false);
        Assert.Equal("https://api.example.test/api/v1/teams/KjkAJW/support_tickets?all=false", harness.Handler.Uri!.ToString());

        harness.Handler.Respond = () => MockHandler.Json(HttpStatusCode.OK, Catalog.Text("analytics"));
        await harness.Client.Analytics.GetAsync();
        Assert.Equal("https://api.example.test/api/v1/teams/KjkAJW/analytics", harness.Handler.Uri!.ToString());
    }

    [Fact]
    public async Task Required_query_parameters_raise_when_missing()
    {
        using var harness = new Harness();

        await Assert.ThrowsAnyAsync<ArgumentException>(() => harness.Client.Recipients.GetAsync(""));
        await Assert.ThrowsAnyAsync<ArgumentException>(() => harness.Client.SendingDomains.CanISendThisResultAsync("HsVtYk", ""));
        Assert.Null(harness.Handler.Method);
    }

    [Fact]
    public async Task New_team_scoped_calls_require_team_id()
    {
        using var harness = new Harness(teamId: null);

        await Assert.ThrowsAsync<InvalidOperationException>(() => harness.Client.IpPools.ListAsync());
        await Assert.ThrowsAsync<InvalidOperationException>(() => harness.Client.Status.GetAsync());
        await Assert.ThrowsAsync<InvalidOperationException>(() => harness.Client.Recipients.GetAsync("dest@example.com"));
    }

    [Fact]
    public async Task Outbound_raw_error_raises()
    {
        using var harness = new Harness();
        harness.Handler.Respond = () => MockHandler.Json(HttpStatusCode.Forbidden, Catalog.Text("error_403"));

        await Assert.ThrowsAsync<ApiException>(() => harness.Client.OutboundMessages.RawAsync("OuTbMs"));
    }

    static void AssertJsonEqual(string expected, string actual)
    {
        using var expectedDoc = JsonDocument.Parse(expected);
        using var actualDoc = JsonDocument.Parse(actual);
        Assert.Equal(
            JsonSerializer.Serialize(expectedDoc.RootElement),
            JsonSerializer.Serialize(actualDoc.RootElement));
    }
}
