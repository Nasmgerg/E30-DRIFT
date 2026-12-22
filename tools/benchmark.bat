@echo off
rem Measures the frame rate and the time of every render pass with both graphics drivers.
rem Takes about two minutes; do not touch the PC while it runs. Results: build\benchmark_*.txt
set GAME=%~dp0..\build\E30-Drift\E30-Drift.exe
for %%D in (d3d12 vulkan) do (
  echo Measuring with %%D ...
  start "" /wait "%GAME%" --rendering-driver %%D --gpu-profile --disable-vsync --log-file "%TEMP%\e30_benchmark.log" -- --benchmark "%~dp0..\build\benchmark_%%D.txt"
)
echo Done. The results are in the build folder.
pause
