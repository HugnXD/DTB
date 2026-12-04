"""Chạy ứng dụng: python run.py  (trình duyệt tự mở http://127.0.0.1:5000)"""
import threading
import webbrowser

from app import create_app

app = create_app()

if __name__ == "__main__":
    print("Ứng dụng chạy tại http://127.0.0.1:5000  (nhấn Ctrl+C để tắt)")
    threading.Timer(1.5, lambda: webbrowser.open("http://127.0.0.1:5000")).start()
    app.run(host="127.0.0.1", port=5000, debug=False)
