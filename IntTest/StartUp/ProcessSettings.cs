namespace AtomiCloud.DotnetBase.IntTest.StartUp;

/// <summary>
/// The tests that change the PROCESS environment. They share one collection that never runs in
/// parallel with any other, because every host in this suite reads the same variables.
/// </summary>
[CollectionDefinition(Name, DisableParallelization = true)]
public sealed class ProcessSettingsCollection
{
    /// <summary>The name a test class joins the collection by.</summary>
    public const string Name = "process settings";
}

/// <summary>
/// Settings in the service's own <c>ATOMI_</c> environment form, put back on disposal so that no
/// later host inherits them.
/// </summary>
internal sealed class ProcessSettings : IDisposable
{
    private readonly Dictionary<string, string?> _before = [];

    /// <summary>Publishes the settings, keyed exactly as the real configuration keys them.</summary>
    /// <param name="settings">Configuration keys such as <c>db_init:migrate</c>, with their values.</param>
    public ProcessSettings(params IEnumerable<KeyValuePair<string, string?>> settings)
    {
        foreach (var setting in settings)
        {
            var name = "ATOMI_" + setting.Key.Replace(":", "__", StringComparison.Ordinal).ToUpperInvariant();
            this._before.TryAdd(name, Environment.GetEnvironmentVariable(name));
            Environment.SetEnvironmentVariable(name, setting.Value);
        }
    }

    /// <summary>Puts every variable back to what it was.</summary>
    public void Dispose()
    {
        foreach (var (name, value) in this._before) Environment.SetEnvironmentVariable(name, value);
    }
}
