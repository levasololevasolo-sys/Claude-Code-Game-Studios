@echo off
rem FPS check on a real video card (review P0-14). Double-click, or drag
rem Godot's .exe onto this file. Results: production\qa\evidence\perf-gpu*\
set GODOT=%~1
if "%GODOT%"=="" set GODOT=godot
cd /d "%~dp0..\.."
echo Running the FPS check (Forward+)...
"%GODOT%" --path . -- --perf-check="%CD%\production\qa\evidence\perf-gpu-forward" --fresh --save=user://perf_check_save.json
echo Running the FPS check (Compatibility)...
"%GODOT%" --path . --rendering-method gl_compatibility -- --perf-check="%CD%\production\qa\evidence\perf-gpu-compat" --fresh --save=user://perf_check_save.json
echo Done. Send the two perf-check-log.txt files from production\qa\evidence\perf-gpu-*\
pause
