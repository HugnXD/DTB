@echo off
chcp 65001 >nul
cd /d "%~dp0"
if not exist ".venv\Scripts\python.exe" (
  echo Lan dau chay: dang tao moi truong ao va cai thu vien...
  python -m venv .venv || goto loi
  ".venv\Scripts\python.exe" -m pip install -r requirements.txt || goto loi
)
".venv\Scripts\python.exe" run.py
pause
exit /b

:loi
echo.
echo Khong cai duoc. Hay kiem tra may da cai Python 3.10 tro len va co mang Internet.
pause
