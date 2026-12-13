@echo off
setlocal
cd /d "%~dp0"
where py >nul 2>nul
if not errorlevel 1 (
  py -3 "%~dp0GitHub-Yukle.py"
  goto finished
)
where python >nul 2>nul
if errorlevel 1 (
  echo Python 3 bulunamadi. https://www.python.org/downloads/windows/ adresinden kurun.
  goto finished
)
python "%~dp0GitHub-Yukle.py"
:finished
echo.
echo Sonuc yukarida. Hata varsa GitHub-Yukleme.log dosyasini kontrol edin.
pause
