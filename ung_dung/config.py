"""Cấu hình ứng dụng.

Không ghi tài khoản hay mật khẩu MySQL nào ở đây: người dùng tự nhập tài khoản
sManager ở màn hình đăng nhập. Muốn đổi máy chủ MySQL thì đặt biến môi trường
DB_HOST, DB_PORT, DB_NAME trước khi chạy (mặc định là MySQL trên chính máy này).
"""
import os
import secrets


class Config:
    DB_HOST = os.environ.get("DB_HOST", "localhost")
    DB_PORT = int(os.environ.get("DB_PORT", "3306"))
    DB_NAME = os.environ.get("DB_NAME", "restaurant_cafe")

    # Khóa ký cookie phiên đăng nhập. Mỗi lần khởi động lại ứng dụng sẽ sinh khóa mới,
    # nên mọi người phải đăng nhập lại: chấp nhận được với ứng dụng demo.
    SECRET_KEY = os.environ.get("SECRET_KEY") or secrets.token_hex(32)
