using System.Net;
using System.Net.Sockets;
using Amazon.S3;
using AtomiCloud.Diene.StandardConfig.Presets;
using AtomiCloud.Diene.StandardConfig.Storage;
using AtomiCloud.Diene.StandardConfig.TestHelper.Containers;
using AtomiCloud.DotnetBase.App;
using AtomiCloud.DotnetBase.App.Adapters.Postgres;
using AtomiCloud.DotnetBase.App.StartUp;
using AtomiCloud.DotnetBase.App.StartUp.Registration;
using FluentAssertions;
using Microsoft.EntityFrameworkCore;

namespace AtomiCloud.DotnetBase.IntTest.StartUp;

/// <summary>
/// The one-shot job that runs before every rollout, against a real database, cache and object
/// store. A fault here blocks a deployment or starts it against a schema that is not there.
/// </summary>
[Collection(ProcessSettingsCollection.Name)]
public class DbInit_RunAsync : IAsyncLifetime
{
    private const string NewBucket = "made-by-db-init";

    // The community-maintained build: upstream MinIO no longer publishes container images, and the
    // helper's own default still names the upstream one.
    private const string StorageImage =
        "pgsty/minio:RELEASE.2026-08-04T00-00-00Z" +
        "@sha256:b6bfe7239bfc83fb90d31612d9704d86039dd714f7904b3f1ad68f211e602372";

    private StartedPreset<PostgresBlock, PostgresOption>? _postgres;
    private StartedPreset<CacheBlock, CacheOption>? _cache;
    private StartedPreset<StorageBlock, StorageOption>? _storage;

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    public async ValueTask InitializeAsync()
    {
        this._postgres = await StandardConfigContainers.StartPostgresAsync(cancellationToken: Ct);
        this._cache = await StandardConfigContainers.StartCacheAsync(cancellationToken: Ct);
        this._storage = await StandardConfigContainers.StartStorageAsync(
            new StartStorageOptions { Image = StorageImage }, Ct);
    }

    public async ValueTask DisposeAsync()
    {
        if (this._storage is not null) await this._storage.DisposeAsync();
        if (this._cache is not null) await this._cache.DisposeAsync();
        if (this._postgres is not null) await this._postgres.DisposeAsync();
    }

    [Fact]
    public async Task It_should_prepare_an_empty_environment_and_change_nothing_on_a_second_run()
    {
        // Arrange: a first install. Nothing is migrated and the configured bucket does not exist.
        using var settings = new ProcessSettings(
        [
            .. this.Dependencies(),
            new("storage:MAIN:bucket", NewBucket),
            new("db_init:check_reachability", "true"),
            new("db_init:create_bucket", "true"),
            new("db_init:migrate", "true"),
            new("db_init:seed", "true"),
        ]);
        (await this.Buckets()).Should().NotContain(NewBucket);

        // Act: through the real entry point, with the argument the Job passes.
        var first = await Program.Main([RunModeSelection.DbInitArgument]);

        // Assert
        first.Should().Be(DbInit.Success);
        (await this.Buckets()).Should().Contain(NewBucket);
        (await this.PendingMigrations()).Should().BeEmpty();
        var seeded = await this.Notes();
        seeded.Should().ContainSingle().Which.Title.Should().Be("Welcome");

        // Act: every upgrade runs the job again.
        var second = await Program.Main([RunModeSelection.DbInitArgument]);

        // Assert
        second.Should().Be(DbInit.Success);
        (await this.Notes()).Should().BeEquivalentTo(seeded, "a second run must not seed a second copy");
    }

    [Fact]
    public async Task It_should_leave_out_every_step_that_is_switched_off()
    {
        // Arrange
        using var settings = new ProcessSettings(
        [
            .. this.Dependencies(),
            new("storage:MAIN:bucket", NewBucket),
            new("db_init:check_reachability", "false"),
            new("db_init:create_bucket", "false"),
            new("db_init:migrate", "false"),
            new("db_init:seed", "false"),
        ]);

        // Act
        var exit = await DbInit.RunAsync([]);

        // Assert
        exit.Should().Be(DbInit.Success);
        (await this.Buckets()).Should().NotContain(NewBucket);
        (await this.PendingMigrations()).Should().NotBeEmpty();
    }

    [Theory]
    [InlineData("postgres:MAIN:port", "true")]
    [InlineData("cache:MAIN:port", "true")]
    [InlineData("storage:MAIN:endpoint", "true")]
    [InlineData("postgres:MAIN:port", "false")]
    public async Task It_should_fail_when_a_dependency_is_not_there(string key, string checkFirst)
    {
        // Arrange: port 1 refuses connections. With the check the job must give up after its
        // window; without it the migration itself must fail the job, not pass over the fault.
        using var settings = new ProcessSettings(
        [
            .. this.Dependencies(),
            new(key, key.EndsWith("endpoint", StringComparison.Ordinal) ? "http://127.0.0.1:1" : "1"),
            new("db_init:check_reachability", checkFirst),
            new("db_init:reachability_timeout", "PT2S"),
            new("db_init:reachability_window", "PT3S"),
            new("db_init:create_bucket", "false"),
            new("db_init:migrate", "true"),
            new("db_init:seed", "true"),
        ]);

        // Act
        var exit = await DbInit.RunAsync([]);

        // Assert
        exit.Should().Be(DbInit.Failure);
    }

    [Theory]
    [InlineData("postgres:MAIN:port")]
    [InlineData("storage:MAIN:endpoint")]
    public async Task It_should_fail_when_a_dependency_accepts_but_never_answers(string key)
    {
        // Arrange: the kernel accepts the connection, and nobody ever reads it. The only try ends
        // together with the window, so its timeout is what the job has to report.
        using var silent = new TcpListener(IPAddress.Loopback, 0);
        silent.Start();
        var port = ((IPEndPoint)silent.LocalEndpoint).Port;
        using var settings = new ProcessSettings(
        [
            .. this.Dependencies(),
            new(key, key.EndsWith("endpoint", StringComparison.Ordinal) ? $"http://127.0.0.1:{port}" : $"{port}"),
            new("db_init:check_reachability", "true"),
            new("db_init:reachability_timeout", "PT2S"),
            new("db_init:reachability_window", "PT2S"),
        ]);

        // Act
        var exit = await DbInit.RunAsync([]);

        // Assert
        exit.Should().Be(DbInit.Failure);
    }

    private IEnumerable<KeyValuePair<string, string?>> Dependencies() =>
    [
        .. this._postgres!.ConfigurationValues(PostgresOption.Key),
        .. this._cache!.ConfigurationValues(CacheOption.Key),
        .. this._storage!.ConfigurationValues(StorageOption.Key),
    ];

    private NoteDbContext Database() => new(new DbContextOptionsBuilder<NoteDbContext>()
        .UseNpgsql(PersistenceRegistration.ConnectionString(this._postgres!.Block.Named(this._postgres.Key)))
        .Options);

    private async Task<IReadOnlyList<string>> PendingMigrations()
    {
        await using var context = this.Database();
        return [.. await context.Database.GetPendingMigrationsAsync(Ct)];
    }

    private async Task<IReadOnlyList<(string Id, string Title)>> Notes()
    {
        await using var context = this.Database();
        var notes = await context.Notes.AsNoTracking().ToListAsync(Ct);
        return [.. notes.Select(note => (note.Id, note.Title))];
    }

    private async Task<IReadOnlyList<string>> Buckets()
    {
        var storage = this._storage!.Block.Named(this._storage.Key);
        using var client = new AmazonS3Client(
            storage.AccessKeyId, storage.SecretAccessKey, S3BlockStorage.ClientConfig(storage));
        var answer = await client.ListBucketsAsync(Ct);
        return [.. (answer.Buckets ?? []).Select(bucket => bucket.BucketName)];
    }
}
