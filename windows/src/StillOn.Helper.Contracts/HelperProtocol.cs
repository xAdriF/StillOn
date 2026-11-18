using System.Text.Json;

namespace StillOn.Helper.Contracts;

public static class HelperProtocol
{
    public const string PipeName = "StillOnHelper";
    public const string ServiceName = "StillOnHelper";
    public const int DefaultLeaseSeconds = 120;

    public static readonly JsonSerializerOptions Json = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        PropertyNameCaseInsensitive = true
    };
}

public static class HelperCommands
{
    public const string Status = "status";
    public const string Apply = "apply";
    public const string Restore = "restore";
    public const string Renew = "renew";
}

public sealed record HelperRequest(string Token, string Command, int LeaseSeconds = 0);

public sealed record HelperResponse(
    bool Ok,
    string? Error = null,
    bool Installed = false,
    bool Applied = false,
    int LeaseSecondsRemaining = 0,
    int? AcLid = null,
    int? DcLid = null,
    int? OriginalAcLid = null,
    int? OriginalDcLid = null)
{
    public static HelperResponse Failure(string error) => new(false, error);
}
