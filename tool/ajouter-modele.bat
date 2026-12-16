@echo off
rem Double-click to add a model to the catalogue from its link.
cd /d "%~dp0.."
set /p URL=Lien du modele : 
where py >nul 2>nul
if %errorlevel%==0 (set PY=py) else (set PY=python)
%PY% tool\add_model.py "%URL%"
echo.
pause
