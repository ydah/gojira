@echo off
cd /d %~dp0
echo Open http://localhost:8000/ (press Ctrl+C to stop)
python -m http.server 8000 --bind 127.0.0.1
