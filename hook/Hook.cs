using System; using System.Collections.Generic; using System.Diagnostics; using System.IO; using System.Linq;
// Writes the call stack of every "index out of range", method names only.
internal static class StartupHook
{
    static readonly HashSet<string> Seen = new();
    public static void Initialize() => AppDomain.CurrentDomain.FirstChanceException += (_, e) =>
    {
        if (e.Exception is not (IndexOutOfRangeException or ArgumentOutOfRangeException)) return;
        var frames = new StackTrace(1, true).GetFrames().Select(f => { var m = f.GetMethod(); return $"  {m?.DeclaringType?.FullName}.{m?.Name}({string.Join(", ", m?.GetParameters().Select(p => p.ParameterType.Name) ?? [])}) +{Path.GetFileName(f.GetFileName())}:{f.GetFileLineNumber()}"; });
        var text = $"{e.Exception.GetType().Name}\n{string.Join("\n", frames.Take(40))}\n";
        lock (Seen) { if (Seen.Add(text)) File.AppendAllText($"{Environment.GetEnvironmentVariable("HOOK_OUT")}.{Environment.ProcessId}", text); }
    };
}
