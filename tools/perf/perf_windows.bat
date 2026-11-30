@echo off
setlocal
rem FPS check on a real video card (review P0-14, redesign T-7). Double-click, or
rem drag Godot's .exe onto this file. Results: production\qa\evidence\perf-gpu*\
rem VSync is off (the monitor's 144 Hz capped it). Both runs together take under
rem 3 minutes (QA-07): the world's and the room's parts are grouped by class and
rem sampled by draw calls (--perf-full), the timed part measures stop at 70 s of
rem each run (--perf-budget-s=70). Each run writes perf-check-log.txt line by line.
rem Exit code 0 = within assets\data\budgets.json (the nightly runner), 1 = over, 2 = no Godot.
set GODOT=%~1
if "%GODOT%"=="" set GODOT=godot
rem a dragged-on path must exist; a bare name must be on PATH
where "%GODOT%" >nul 2>nul
if errorlevel 1 if not exist "%GODOT%" (
  echo Godot not found: "%GODOT%". Drag Godot's .exe onto this file or put godot on PATH.
  if not defined CI pause
  exit /b 2
)
cd /d "%~dp0..\.."
rem forward slashes: with %CD%'s backslashes the logs landed in the project root
set OUT=%CD:\=/%/production/qa/evidence
set RC=0
echo Running the FPS check (Forward+)...
"%GODOT%" --path . --disable-vsync -- --perf-check="%OUT%/perf-gpu-forward" --perf-full --perf-budget-s=70 --fresh --save=user://perf_check_save.json
if errorlevel 1 set RC=1
echo Running the FPS check (Compatibility)...
"%GODOT%" --path . --disable-vsync --rendering-method gl_compatibility -- --perf-check="%OUT%/perf-gpu-compat" --perf-full --perf-budget-s=70 --fresh --save=user://perf_check_save.json
if errorlevel 1 set RC=1
rem the budget gate, when Python is installed (the log is a plain text file anyway)
where python >nul 2>nul
if not errorlevel 1 (
  python tools\perf\check_budgets.py production\qa\evidence\perf-gpu-forward\perf-check-log.txt gpu || set RC=1
  python tools\perf\check_budgets.py production\qa\evidence\perf-gpu-compat\perf-check-log.txt gpu || set RC=1
)
echo Done. Send the two perf-check-log.txt files from production\qa\evidence\perf-gpu-*\
if not defined CI pause
exit /b %RC%
