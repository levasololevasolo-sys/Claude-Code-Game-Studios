@echo off
rem FPS check on a real video card (review P0-14). Double-click, or drag
rem Godot's .exe onto this file. Results: production\qa\evidence\perf-gpu*\
rem VSync is off (the monitor's 144 Hz capped it); each run takes about 2 minutes
rem and writes its log line by line. Add --perf-full after --fresh for every room part.
set GODOT=%~1
if "%GODOT%"=="" set GODOT=godot
cd /d "%~dp0..\.."
rem forward slashes: with %CD%'s backslashes the logs landed in the project root
set OUT=%CD:\=/%/production/qa/evidence
echo Running the FPS check (Forward+)...
"%GODOT%" --path . --disable-vsync -- --perf-check="%OUT%/perf-gpu-forward" --fresh --save=user://perf_check_save.json
echo Running the FPS check (Compatibility)...
"%GODOT%" --path . --disable-vsync --rendering-method gl_compatibility -- --perf-check="%OUT%/perf-gpu-compat" --fresh --save=user://perf_check_save.json
echo Done. Send the two perf-check-log.txt files from production\qa\evidence\perf-gpu-*\
pause
