# UI preview (mockup)

Bản dựng lại bằng web (HTML/CSS/JS) của 4 màn hình trong đợt rework, để xem
layout mà không cần Mac/Xcode. Màu, kích thước, bán kính góc lấy trực tiếp từ
các file Swift tương ứng.

| Trang | File Swift |
|---|---|
| SpringBoard (wallpaper, Spotlight, dock, grid 4 cột, trang Hidden khoá Face ID, context menu) | `LCSpringBoardView.swift` |
| Apps · List / Grid | `LCAppListView.swift` + `LCAppGridCell.swift` |
| Dashboard (rail + overview + stat tiles + status) | `LCDashboardView.swift` |
| Pro (rail + filter + table + detail panel nhúng `LCAppSettingsView`) | `LCProView.swift` |
| Settings → Interface (picker `LCUIMode`) | `LCSettingsView.swift` |

Chạy: `python3 -m http.server 8000` trong thư mục này rồi mở
<http://localhost:8000/>. `preview-single.html` là bản gộp 1 file (inline CSS/JS)
để mở trực tiếp hoặc gửi đi.

Không phải app thật — dữ liệu app là mẫu, các nút chỉ mô phỏng hành vi.
