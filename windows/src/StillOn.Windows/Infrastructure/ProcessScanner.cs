using System.Diagnostics;
using System.Management;
using StillOn.Core.Models;

namespace StillOn.Infrastructure;

/// <summary>
/// Enumerates processes and computes a smoothed CPU percentage per process.
/// WMI supplies command lines, which is how agents launched through Node are
/// found without reading their files.
/// </summary>
public sealed class ProcessScanner
{
    private readonly Dictionary<int, (TimeSpan Cpu, DateTimeOffset At)> _previous = [];
    private readonly int _processorCount = Math.Max(1, Environment.ProcessorCount);

    public IReadOnlyList<ProcessSample> Scan()
    {
        var samples = new List<ProcessSample>();
        var now = DateTimeOffset.UtcNow;

        if (!OperatingSystem.IsWindows())
            return samples;

        try
        {
            using var searcher = new ManagementObjectSearcher(
                "SELECT ProcessId, Name, CommandLine FROM Win32_Process");
            using var results = searcher.Get();

            foreach (ManagementObject item in results)
            {
                int pid;
                try { pid = Convert.ToInt32(item["ProcessId"]); }
                catch { continue; }

                var name = item["Name"] as string ?? string.Empty;
                var commandLine = item["CommandLine"] as string ?? string.Empty;

                double cpu = 0;
                DateTimeOffset started;
                try
                {
                    using var process = Process.GetProcessById(pid);
                    started = process.StartTime.ToUniversalTime();
                    var total = process.TotalProcessorTime;
                    if (_previous.TryGetValue(pid, out var previous))
                    {
                        var elapsed = (now - previous.At).TotalMilliseconds;
                        if (elapsed > 100)
                        {
                            var delta = (total - previous.Cpu).TotalMilliseconds;
                            cpu = Math.Clamp(delta / elapsed / _processorCount * 100, 0, 100);
                        }
                    }
                    _previous[pid] = (total, now);
                }
                catch
                {
                    started = now;
                }

                samples.Add(new ProcessSample(pid, name, commandLine, started, cpu));
            }
        }
        catch (Exception exception)
        {
            Debug.WriteLine($"Process scan failed: {exception.Message}");
        }

        var alive = samples.Select(sample => sample.ProcessId).ToHashSet();
        foreach (var pid in _previous.Keys.Where(pid => !alive.Contains(pid)).ToList())
            _previous.Remove(pid);

        return samples;
    }
}
