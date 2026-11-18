using System.Runtime.InteropServices;

namespace StillOn.Infrastructure;

/// <summary>
/// Keeps the system awake with SetThreadExecutionState. The call is
/// thread-affine, so a dedicated thread owns the request for its lifetime.
/// </summary>
public sealed class IdleSleepGuard : IDisposable
{
    private const uint EsContinuous = 0x80000000;
    private const uint EsSystemRequired = 0x00000001;

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint SetThreadExecutionState(uint flags);

    private readonly object _gate = new();
    private Thread? _thread;
    private ManualResetEventSlim? _stop;

    public bool IsActive { get; private set; }

    public bool Acquire()
    {
        lock (_gate)
        {
            if (IsActive) return true;

            if (!OperatingSystem.IsWindows())
            {
                IsActive = true;
                return true;
            }

            var stop = new ManualResetEventSlim(false);
            var thread = new Thread(() => Run(stop))
            {
                IsBackground = true,
                Name = "StillOn idle-sleep guard"
            };
            thread.Start();
            _stop = stop;
            _thread = thread;
            IsActive = true;
            return true;
        }
    }

    public void Release()
    {
        lock (_gate)
        {
            if (!IsActive) return;
            IsActive = false;
            _stop?.Set();
            _thread?.Join(TimeSpan.FromSeconds(1));
            _stop?.Dispose();
            _stop = null;
            _thread = null;
        }
    }

    private static void Run(ManualResetEventSlim stop)
    {
        try
        {
            SetThreadExecutionState(EsContinuous | EsSystemRequired);
            while (!stop.Wait(TimeSpan.FromSeconds(20)))
                SetThreadExecutionState(EsContinuous | EsSystemRequired);
        }
        finally
        {
            SetThreadExecutionState(EsContinuous);
        }
    }

    public void Dispose() => Release();
}
