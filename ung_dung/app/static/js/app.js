// Các xử lý nhỏ phía trình duyệt. Mọi kiểm tra ở đây đều được làm lại ở máy chủ
// (Controller) và trong MySQL (thủ tục, trigger, CHECK), nên tắt JavaScript vẫn an toàn.
(function () {
  // 1. Hỏi xác nhận trước các thao tác xóa / hủy / thanh toán (form có data-confirm)
  document.addEventListener("submit", function (e) {
    var form = e.target;
    if (form.dataset.confirm && !window.confirm(form.dataset.confirm)) {
      e.preventDefault();
      e.stopImmediatePropagation();
    }
  }, true);

  // 2. Form mở đơn: đơn mang đi thì khóa ô chọn bàn
  var chonBan = document.getElementById("ma_ban");
  var loaiDon = document.querySelectorAll('input[name="loai"]');
  function capNhatBan() {
    var dangChon = document.querySelector('input[name="loai"]:checked');
    var mangDi = dangChon && dangChon.value === "Takeaway";
    if (chonBan) {
      chonBan.disabled = mangDi;
      if (mangDi) chonBan.value = "";
    }
  }
  loaiDon.forEach(function (o) { o.addEventListener("change", capNhatBan); });
  capNhatBan();

  // 3. Form món ăn: kiểm tra từng ô ngay khi nhập
  var form = document.getElementById("form-mon");
  if (!form) return;

  function giaSo(chuoi) {
    var sach = chuoi.replace(/[.,\sđ]/gi, "");
    return /^\d+$/.test(sach) ? Number(sach) : null;
  }
  var luat = {
    ten: function (v) {
      v = v.trim();
      if (!v) return "Hãy nhập tên món.";
      if (v.length > 100) return "Tên món dài tối đa 100 ký tự.";
      return "";
    },
    don_gia: function (v) {
      var n = giaSo(v);
      if (n === null) return "Đơn giá phải là số nguyên, ví dụ 35000.";
      if (n <= 0) return "Đơn giá phải lớn hơn 0.";
      if (n > 5000000) return "Đơn giá không vượt quá 5.000.000đ.";
      if (n % 1000) return "Đơn giá phải là bội số của 1.000đ.";
      return "";
    },
    ma_danh_muc: function (v) { return v ? "" : "Hãy chọn danh mục."; },
    nhan: function (v) {
      return v.split(",").some(function (t) { return t.trim().length > 30; })
        ? "Mỗi nhãn dài tối đa 30 ký tự." : "";
    }
  };

  function kiemTra(ten) {
    var o = form.elements[ten];
    if (!o) return true;
    var loi = luat[ten](o.value);
    var noiHien = document.getElementById("loi-" + ten);
    if (noiHien) noiHien.textContent = loi;
    o.classList.toggle("sai", !!loi);
    o.setAttribute("aria-invalid", loi ? "true" : "false");
    return !loi;
  }

  Object.keys(luat).forEach(function (ten) {
    var o = form.elements[ten];
    if (!o) return;
    o.addEventListener("blur", function () { kiemTra(ten); });
    o.addEventListener("input", function () { if (o.classList.contains("sai")) kiemTra(ten); });
    o.addEventListener("change", function () { kiemTra(ten); });
  });

  form.addEventListener("submit", function (e) {
    var hopLe = Object.keys(luat).map(kiemTra).every(Boolean);
    if (!hopLe) {
      e.preventDefault();
      var oSai = form.querySelector(".sai");
      if (oSai) oSai.focus();
    }
  });

  // Hiện giá đã định dạng kiểu Việt Nam ngay cạnh ô đơn giá
  var oGia = form.elements["don_gia"];
  var xemGia = document.getElementById("xem-gia");
  function hienGia() {
    var n = giaSo(oGia.value);
    xemGia.textContent = n ? "= " + n.toLocaleString("vi-VN") + "đ" : "";
  }
  if (oGia && xemGia) { oGia.addEventListener("input", hienGia); hienGia(); }
})();
