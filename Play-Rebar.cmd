@echo off
setlocal EnableExtensions DisableDelayedExpansion
if not "%~1"=="" if /i not "%~1"=="pareto-residency" (
  echo Usage: Play-Rebar.cmd pareto-residency 1>&2
  exit /b 2
)
if not defined REBAR_GAME_DIR set "REBAR_GAME_DIR=%~dp0..\NVIDIA.Xbox.v1.0.2.1"
if not exist "%REBAR_GAME_DIR%\game_scarlett_master.exe" (
  echo Set REBAR_GAME_DIR to your own dump folder containing game_scarlett_master.exe. 1>&2
  exit /b 2
)
set "runner=%~dp0rebar-3d-rtx-pareto-residency.exe"
if not exist "%runner%" set "runner=%~dp0target\release\rebar.exe"
if not exist "%runner%" (
  echo Extract the Windows release or run cargo build --release --locked -p rebar. 1>&2
  exit /b 2
)
if not defined REBAR_AMBIENT_AIR set "REBAR_AMBIENT_AIR=1.5"
if not defined REBAR_CACHE_DIR if defined REBAR_HOME set "REBAR_CACHE_DIR=%REBAR_HOME%\cache-pareto"
if not defined REBAR_CACHE_DIR set "REBAR_CACHE_DIR=%LOCALAPPDATA%\Rebar\cache-pareto"
if not defined REBAR_TEXTURE_NO_WAIT set "REBAR_TEXTURE_NO_WAIT=1"
if not defined REBAR_RELAY set "REBAR_RELAY=2"
if not defined REBAR_WIDE_BACK set "REBAR_WIDE_BACK=1"
if not defined REBAR_CARD_REHASH_RUNS set "REBAR_CARD_REHASH_RUNS=1"
if not defined REBAR_JOIN_COPIES set "REBAR_JOIN_COPIES=1"
if not defined REBAR_INDIRECT_WINDOW set "REBAR_INDIRECT_WINDOW=1"
if not defined REBAR_RELAY_COPY set "REBAR_RELAY_COPY=1"
if not defined REBAR_CARD_STEPS set "REBAR_CARD_STEPS=2"
if not defined REBAR_INDIRECT_BATCH set "REBAR_INDIRECT_BATCH=2"
if not defined REBAR_MAP_THREADS set "REBAR_MAP_THREADS=1"
if not defined REBAR_CARD_AWAKE set "REBAR_CARD_AWAKE=0"
if not defined REBAR_SHOW_AFTER set "REBAR_SHOW_AFTER=1"
if not defined REBAR_AMBIENT set "REBAR_AMBIENT=0.8"
if not defined REBAR_THIN set "REBAR_THIN=1"
if not defined REBAR_JOIN_PARTS set "REBAR_JOIN_PARTS=8"
if not defined REBAR_UPLOAD_AHEAD set "REBAR_UPLOAD_AHEAD=1"
if not defined REBAR_LEVELS_ON_DEMAND set "REBAR_LEVELS_ON_DEMAND=1"
if not defined REBAR_CARD_BUFFERS_MIN_KB set "REBAR_CARD_BUFFERS_MIN_KB=64"
if not defined REBAR_LOG if not defined RUST_LOG set "REBAR_LOG=warn"
"%runner%" run "%REBAR_GAME_DIR%\game_scarlett_master.exe" --console series-s --execute
exit /b %errorlevel%
