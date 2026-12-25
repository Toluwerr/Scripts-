# RoChess Advisor

Version1.2 adds a split Instructions tab and a Windows helper watcher. The existing Reconnect button remains an immediate connection retry. Double-click Setup.vbs for a one-time install with PowerShell hidden, or use the PowerShell setup command below. Setup logs are stored in LOCALAPPDATA/RoChessAdvisor/setup.log. The watcher starts at login with AutoStart and restarts the helper after two failed health checks. Run setup once again to upgrade an older installation. Start.cmd and `& "$env:LOCALAPPDATA\RoChessAdvisor\Watch.ps1"` start the watcher without keeping a terminal open. One per-user mutex prevents duplicate watchers.

Version1.1 adds an Engine selector: Stockfish or Game engine. Touch devices without a hardware keyboard default to Game engine, using RoChess Vortex and its built-in local fallback without the Windows helper. Native strength uses the game's bot profiles and its current maximum rating2800; Stockfish keeps its separate UCI strength controls. Native arrows, active-match gating and legal/stale-result checks apply to both providers.25 source-loaded lifecycle/adapter checks passed, plus live legal opening and custom-position recommendations.

Runs the latest official stable Stockfish on each user's Windows computer. Stockfish 19 is the latest stable release verified on December 25, 2026. The helper checks GitHub's official latest-release endpoint on launch rather than pinning the engine version. Engine archives are checked against the release's SHA-256 digest. Official Stockfish license and source information remain in its extracted distribution.

## Setup for each user

Run this in normal PowerShell; administrator access is unnecessary:

```powershell
& ([scriptblock]::Create((irm 'https://raw.githubusercontent.com/Toluwerr/Scripts-/main/rochess-helper/Install.ps1'))) -AutoStart
```

This installs the helper into `%LOCALAPPDATA%\RoChessAdvisor`, downloads a portable Node.js runtime if needed, downloads the latest official Stockfish, and starts the helper. `-AutoStart` adds a shortcut to your own Windows Startup folder so the helper starts when you sign in. Downloads are cached; repeating the command reuses the installed runtime and engine and checks for updates. Initial setup can take a few minutes. Omit `-AutoStart` if you prefer to start it manually.

After setup, run the script in RoChess:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Toluwerr/Scripts-/main/Rochess.lua"))()
```

With automatic startup enabled, future use only needs the Roblox script. Otherwise, rerun the PowerShell command or open `%LOCALAPPDATA%\RoChessAdvisor\Start.cmd`. Running it while the helper is already active reuses that process. To disable automatic startup, open the Windows Startup folder (`shell:startup`) and delete only `RoChess Advisor.lnk`.

Manual alternative: extract `RochessHelper.zip` and double-click `Start.cmd`. No absolute user-specific paths or engine binaries are embedded in the Roblox script. Windows x64 and ARM64 builds are selected automatically. The executor must support HTTP requests to localhost. A phone by itself cannot run this Windows helper.

## Controls

- Elo: Stockfish's actual supported limiter range, read from UCI. Stockfish 19 supports1320–3190. The final `Max` slider position disables the Elo limiter and uses full strength. This avoids claiming a fixed hardware-independent3400+ Elo rating.
- Think time:100–3000ms per position.
- Move arrow: Rochess's native board arrow renderer, with native knight bends, flip and resize behavior.
- Your turn only: hide recommendations on the opponent's turn.
- Show line: display the principal variation alongside evaluation and search depth.
- Background: latest Reborn local-media background component, blur, dim and opacity, with per-script saved preferences.

The advisor waits for an active bot or online match, clears recommendations outside matches and on game over, validates moves against the game's legal-move engine, and discards responses after the position changes. Standard chess and Stockfish-compatible Chess960 positions are accepted; unsupported rule variants and summoned-piece modes are not analyzed. It advises moves; it does not play moves automatically.

The helper listens only on127.0.0.1:24819. It rejects browser Origin headers and unexpected hosts, uses a per-process local token for analysis requests, and accepts only bounded FEN/UCI input. No positions are sent to an external chess service. Only engine and runtime update checks/downloads contact their official providers.

## Development checks

```powershell
node --test bridge.test.mjs
```

The integration tests run the real installed engine for UCI handshake, mate, promotion, history, Elo limits and serialized requests. Compiler/static checks and native Roblox board lifecycle checks are separate from these tests. Engine strength depends on hardware and thinking time.
