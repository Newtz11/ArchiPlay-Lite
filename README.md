# ArchiPlay Lite v0.2

Hai script PowerShell portable để chơi Archipelago với Hollow Knight, Elden Ring, Minecraft Java Edition và Dark Souls III trên Windows 10/11. Giữ các tệp trong cùng một thư mục khi chép sang RevoltG. Cần Hollow Knight đã cài, Windows PowerShell 5.1 trở lên và `tar.exe` đi kèm Windows để kiểm tra ZIP. Cần Internet khi tải Lumafly hoặc cài mod. Các script chạy với quyền người dùng, miễn là tài khoản có quyền ghi vào thư mục game, save và thư mục xuất ZIP.

## Bản portable v0.2

Tải `ArchiPlay-Lite.zip` và `ArchiPlay-Lite.zip.sha256` từ [pre-release v0.2](https://github.com/Newtz11/ArchiPlay-Lite/releases/tag/v0.2). So sánh mã trong tệp SHA-256 với kết quả `Get-FileHash .\ArchiPlay-Lite.zip -Algorithm SHA256`. Giải nén toàn bộ ZIP, rồi double-click **Start-Game.bat** để bắt đầu hoặc **End-Game.bat** sau khi đã thoát game. Giữ các tệp PowerShell và thư mục `Profiles` cùng thư mục với hai tệp BAT.

**Tình trạng pre-release.** Cả bốn game mới chỉ được kiểm thử trong luồng backup/restore với dữ liệu và tiến trình giả. Chưa có lượt kiểm thử thực tế trên RevoltG. Riêng Hollow Knight, việc tải và dùng lại cache Lumafly đã được kiểm thử trên Windows.

### Phát hành phiên bản tiếp theo

1. Cập nhật README và [CHANGELOG](CHANGELOG.md), sau đó chạy cả hai bộ kiểm thử giả bên dưới. Kiểm tra `git diff --cached` và `git diff --cached --name-only` trước khi commit. Chỉ đưa mã nguồn và tài liệu đã rà soát vào Git.
2. Tạo commit trên `main`. Đổi `v0.3` trong ví dụ thành phiên bản cần phát hành. Chạy các lệnh dưới đây từ thư mục Git với GitHub CLI đã đăng nhập đúng tài khoản. Chạy `gh auth setup-git` nếu Git chưa dùng phiên đăng nhập GitHub CLI.

```powershell
$version = 'v0.3'
git status --short
git tag -a $version -m "ArchiPlay Lite $version"
git push origin main
git push origin $version
New-Item -ItemType Directory -Path dist -Force | Out-Null
git archive --format=zip --prefix=ArchiPlay-Lite/ --output=dist/ArchiPlay-Lite.zip $version -- Start-Game.bat End-Game.bat Start-Game.ps1 End-Game.ps1 GameTools.ps1 SaveTools.ps1 SessionTools.ps1 Profiles README.md CHANGELOG.md
$hash = (Get-FileHash dist/ArchiPlay-Lite.zip -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  ArchiPlay-Lite.zip" | Set-Content dist/ArchiPlay-Lite.zip.sha256 -Encoding ascii
gh release create $version dist/ArchiPlay-Lite.zip dist/ArchiPlay-Lite.zip.sha256 --verify-tag --prerelease --title "ArchiPlay Lite $version" --notes-file "release-notes.md"
```

Tạo `release-notes.md` với thay đổi và mức kiểm thử của phiên bản mới trước khi chạy lệnh cuối. Giải nén thử bản portable và kiểm tra lại SHA-256 của tệp tải về sau khi công khai.
## Elden Ring, Minecraft Java Edition và Dark Souls III

Chạy `Start-Game.ps1` hoặc `End-Game.ps1` và chọn game trong menu. Có thể dán đường dẫn khi được hỏi hoặc dùng các tham số dưới đây. Chọn đúng seed/slot và dành một thư mục mod/runtime riêng cho từng phiên trước khi backup. Dùng cùng tài khoản Steam và phiên bản mod khi chuyển máy. Với các game Steam, tắt Steam Cloud cho game trước khi restore nếu có tùy chọn này.

| Game | Thiết lập bằng công cụ của mod | Dữ liệu trong ZIP |
| --- | --- | --- |
| **Elden Ring** | Giải nén bản Archipelago Randomizer của thefifthmatt vào thư mục riêng. Chạy `randomizer\EldenRingArchipelagoRandomizer.exe`, nạp đúng room/slot và chạy **Randomize for Archipelago**. Start mở Randomizer để bạn bấm **Launch Elden Ring** qua me3 của gói. | Chọn `%APPDATA%\EldenRing\<SteamID>\ap-<seed>-<slot>.sl2` và đúng gói mod. ZIP giữ save, bản phụ cùng tên, cây dữ liệu randomizer của seed, cấu hình AP và profile me3 đã sinh. |
| **Dark Souls III** | Dùng client **4.x** của fswap/nex3. Giải nén gói Windows riêng cho phiên, mở `randomizer\DS3Randomizer.exe` và nạp đúng room/slot một lần. Start gọi `launch-ds3.bat` chính thức của gói để dùng ModEngine3. | Chọn chính xác tệp `.sl2` mà client dùng cho seed trong `%APPDATA%\DarkSoulsIII` hoặc thư mục riêng do mod dùng. ZIP gồm save chứa tiến độ AP, bản phụ cùng tên, dữ liệu randomizer, `apconfig.json` và `me3-config.me3`. Save vanilla mặc định `DS30000.sl2` bị từ chối. |
| **Minecraft Java Edition** | Dùng Archipelago Launcher → **Install APWorld** → **Minecraft Client** cho bản NeoForge phù hợp tệp `.apmc`. Client chính thức cài Java/NeoForge/mod khi cần. Có thể cài server thủ công theo hướng dẫn của mod. Start có thể mở `ArchipelagoLauncher.exe` qua `-LauncherPath`; trong client, tự mở APMC của phiên rồi kết nối bằng Minecraft Java. | Chọn world thật có `level.dat` (toàn bộ dimension, chunks, `playerdata`, `data`, datapack và dữ liệu mod trong world), runtime NeoForge có `mods` (`config`, `defaultconfigs`, `server.properties` nếu có), và thư mục seed của AP Client chứa đúng một `.apmc` cùng `metadata.json` nếu có. |

Hướng dẫn và bản phát hành của từng mod. [Elden Ring setup](https://archipelago.skillysue.nl/tutorial/EldenRing/en_setup_guide) · [Elden Ring mã nguồn và releases](https://github.com/thefifthmatt/SoulsRandomizers/releases) · [Dark Souls III 4.x setup](https://nex-3.com/ds3/setup/) · [Dark Souls III mã nguồn xử lý save](https://github.com/fswap/from-software-archipelago-clients/blob/main/crates/ds3-archipelago/src/save_data.rs) · [Minecraft NeoForgeAP mã nguồn và setup](https://github.com/qixils/NeoForgeAP) · [Minecraft APWorld releases](https://github.com/qixils/NeoForgeAP/releases)

### Lưu ý cho Minecraft

Minecraft Archipelago đặt tiến độ chính trên **Minecraft server**, kể cả khi bạn chơi từ máy thuê. Chỉ backup được world khi bạn có quyền đọc file máy chủ. Nếu chỉ tham gia server của người khác, nhờ người vận hành sao lưu. Không lấy world từ thư mục client `.minecraft\saves` trừ khi đó thực sự là world của phiên đang xử lý.

Minecraft AP Client có thể đặt world dưới runtime NeoForge và giữ `save.apmc` cùng `metadata.json` ở một thư mục khác trong **Minecraft AP Server Directory**. Xem các dòng `With working dir` và `--world` trong log client để xác định runtime và world. Với server thủ công, tạo một bản APData riêng chỉ chứa APMC của phiên, hoặc chọn trực tiếp thư mục APData nếu nó chỉ có một tệp đúng seed. Trước khi backup/restore, chạy `stop` trên console Minecraft, đợi Java thoát và đóng Minecraft Client. Script không dừng tiến trình thay bạn.

### Tham số và cách khôi phục phiên

```powershell
# Ví dụ tạo ZIP của một phiên Elden Ring.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\End-Game.ps1 -SavePath "$env:APPDATA\EldenRing\SteamID\ap-seed-slot.sl2" -ModPath "D:\AP\EldenRing-Seed" -OutputPath "D:\Backups\er-session.zip"

# Ví dụ phục hồi phiên Minecraft sau khi chuẩn bị lại NeoForge/AP Client phù hợp.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-Game.ps1 -ArchivePath "D:\Backups\mc-session.zip" -SavePath "D:\NeoForge\Archipelago-seed-P1" -ModPath "D:\NeoForge" -SessionPath "D:\AP-Minecraft\Archipelago-seed-P1" -LauncherPath "D:\Archipelago\ArchipelagoLauncher.exe"
```

- `-SavePath` là **tệp .sl2** với hai game Souls hoặc **thư mục world** với Minecraft. Khi restore, giữ đúng tên tệp/world trong ZIP. `-ModPath` là thư mục chứa gói mod, không phải thư mục Steam của game. `-SessionPath` chỉ dùng cho Minecraft và trỏ đến thư mục `.apmc`. `-GamePath` ở Start dùng để chỉ định game Steam hoặc bản cài hợp lệ khi tự dò không thấy.
- Cài sẵn cùng bản mod/runtime, launcher, dependency và APWorld tương ứng của host. ZIP giữ dữ liệu đang chơi và cấu hình seed. EXE, DLL, JAR, Java và bộ cài phải lấy lại từ bản phát hành đã dùng. Dùng thư mục mod riêng cho seed để tránh áp cấu hình lên phiên khác. Nếu gói mod dùng đường dẫn tuyệt đối hoặc kết nối cũ, dùng công cụ chính thức để chọn lại game, room và cấu hình đúng seed. Không tạo seed mới để thay thế phiên cần phục hồi.
- ZIP giữ tối đa 8 GiB sau giải nén cho ba game mới. Restore kiểm tra trước game và tên save/world, tạo ZIP dự phòng rồi mới thay tệp. Các tệp bị thay được giữ cạnh bản mới với hậu tố `.archiplay-before-…`. Với Minecraft, thư mục world gốc được giữ cạnh world mới; world mới thay toàn bộ để tránh để sót chunk từ phiên cũ. Nếu cần hoàn tác thủ công, đóng game/server, dùng các bản gốc này hoặc ZIP dự phòng rồi trả đúng đường dẫn.
- Các trường mật khẩu/token ở cấp gốc của `apconfig.json` và `rcon.password` của `server.properties` được bỏ trống trong ZIP. Nhập lại trong công cụ chính thức nếu cần. Các tệp dữ liệu khác được giữ nguyên và có thể chứa thông tin do mod ghi. Chỉ phục hồi ZIP do bạn tạo hoặc nhận từ người tin cậy.
## Bắt đầu chơi Hollow Knight

1. Mở PowerShell tại thư mục ArchiPlay Lite và chạy lệnh dưới đây. Chọn **Hollow Knight**.
2. Chọn thư mục game đã tìm thấy. Script đọc thư viện Steam và thử một số vị trí phổ biến như `D:\Games\Hollow Knight`, `D:\RevoltG\Games\Hollow Knight` hoặc `D:\SteamLibrary\steamapps\common\Hollow Knight`. Nếu RevoltG dùng đường dẫn khác, dán thư mục hoặc đường dẫn `hollow_knight.exe`. Có thể truyền `-GamePath "D:\Games\Hollow Knight"` hoặc đặt biến môi trường `ARCHIPLAY_GAME_PATH`.
3. Nếu thiếu mod, chọn tải Lumafly từ GitHub Releases của tác giả. Trong Lumafly, chọn đúng thư mục game, bật Modding API, cài hoặc bật **Archipelago** và **Archipelago Map Mod**, rồi chấp thuận dependencies do Lumafly đề xuất. Đóng Lumafly và nhấn Enter để script kiểm tra lại. Script nhận diện API và DLL; việc xác minh dependency, phiên bản và khả năng nạp mod thực tế thuộc về Lumafly và game.
4. Chọn **Restore từ ZIP** và dán đường dẫn ZIP, hoặc chọn **Game mới** rồi dùng slot trống trong game, chọn chế độ Archipelago. Lựa chọn game mới giữ các slot hiện có.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-Game.ps1
```

### Steam Cloud và restore

Tắt Steam Cloud riêng cho Hollow Knight trong **Steam → Library → Hollow Knight → Properties** trước khi restore và để tắt trong lần mở game đầu tiên sau restore. Steam Cloud có thể đồng bộ một bản khác lên thư mục vừa phục hồi. Script yêu cầu nhập `RESTORE` để xác nhận, và người dùng tự đổi thiết lập Cloud nếu cần.

ZIP phải chứa ít nhất một save slot Hollow Knight ở gốc, ví dụ `user1.dat`, hoặc trong một thư mục bọc duy nhất tên `Hollow Knight`. Script kiểm tra cấu trúc, CRC và đường dẫn trước khi giải nén vào thư mục tạm cạnh save thật. ZIP có đường dẫn thoát thư mục, tên trùng, liên kết hoặc vượt 2 GiB sau giải nén bị từ chối. Mỗi lần restore là thay toàn bộ cây save, gồm dữ liệu và cấu hình mod nằm trong đó.

Nếu đã có save, script tạo và xác minh ZIP dự phòng tại `%LOCALAPPDATA%\ArchiPlay-Lite\Backups` trước khi đổi tên thư mục gốc. Thư mục gốc được giữ cạnh thư mục save với tên `Hollow Knight - before ArchiPlay ...`. Nếu không thể hoàn thành bước thay thư mục, script thử trả thư mục gốc về vị trí cũ và báo vị trí bản gốc. Để quay lại sau khi game đã ghi save mới, hãy đóng game, chạy lại Start và chọn ZIP dự phòng đã in ra. Sao chép bản ZIP quan trọng ra ngoài máy thuê trước khi trả máy.

## Kết thúc phiên Hollow Knight

Thoát game hoàn toàn, chạy lệnh bên dưới, rồi chọn thư mục hoặc tên ZIP. Enter dùng Documents. Nếu tên ZIP đã tồn tại, chọn tên khác. Script đọc toàn bộ cây `%USERPROFILE%\AppData\LocalLow\Team Cherry\Hollow Knight`, gồm file ẩn, thư mục trống và dữ liệu mod bên trong. Sau khi nén, nó kiểm tra CRC, đối chiếu SHA-256 từng tệp với nguồn, in SHA-256 của ZIP và mở thư mục chứa tệp trong Explorer.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\End-Game.ps1
```

Có thể truyền `-OutputPath "D:\Backups\Hollow-Knight.zip"` để chỉ định nơi lưu và `-NoOpenFolder` nếu không cần mở Explorer. Không đặt tệp ZIP trong thư mục save.

ArchiPlay Lite xử lý save trên máy và không yêu cầu, thu thập hoặc lưu thông tin tài khoản. Bản ZIP giữ nguyên nội dung tệp nguồn, kể cả thông tin kết nối mà game hoặc mod tự ghi trong save. Chỉ chia sẻ ZIP với người được phép đọc chúng.

## Phạm vi và kiểm thử

- Các profile nằm trong `Profiles`. Hai script dùng chung bộ chọn game, quản lý khóa và kiểm tra ZIP. Phần xử lý ba game mới dùng định dạng ZIP theo phiên; Hollow Knight giữ định dạng ZIP v0.1.
- **Đã thử trên Windows với dữ liệu giả:** tìm thư viện Steam dựa trên VDF/manifest, tìm đường dẫn tùy chỉnh, phát hiện DLL bị tắt, chặn thao tác khi game chạy, khóa hai phiên thao tác cùng lúc, chạy hai script với EXE giả, chọn game mới giữ nguyên save. Đã thử backup/restore có dữ liệu mod lồng nhau và thư mục trống, kiểm tra SHA-256/CRC, giữ thư mục gốc, phục hồi ZIP có thư mục bọc và từ chối ZIP lỗi hoặc đường dẫn nguy hiểm.
- **Đã thử tải Lumafly:** tải và dùng lại cache của EXE v3.3.0.0 từ GitHub Releases chính thức. Release không cung cấp digest, nên script kiểm tra kích thước theo metadata và ghi SHA-256 cục bộ để xác minh cache. Hai DLL nhận diện đã được đối chiếu với ZIP phát hành chính thức của mod.
- **Đã thử v0.2 bằng dữ liệu giả:** chạy cả Start và End cho Elden Ring, Minecraft và Dark Souls III; kiểm tra nhiều gốc dữ liệu, định dạng và SHA-256 của ZIP, giữ bản gốc khi restore, từ chối ZIP sai game/sai tên, giữ nguyên save hoặc world khác, kiểm tra Minecraft Java còn chạy và chọn đúng launcher. Chạy lại bộ kiểm thử hồi quy Hollow Knight.
- **Chưa thử thực tế:** cài và nạp mod trong game thật, khởi chạy launcher thật cho ba game mới, chuyển save giữa máy và tài khoản Steam, Steam Cloud, mở Explorer trên RevoltG và kết nối vào Archipelago room đang hoạt động. Chưa xác minh các biến thể save hoặc mod ngoài những phiên bản nêu trên, Minecraft Bedrock, hoặc bản Hollow Knight dùng kho save khác LocalLow.

Chạy lại bộ kiểm thử giả từ thư mục project khi Hollow Knight đã đóng:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-FakeSaves.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-SessionBundles.ps1
```

## Nguồn

- [Hướng dẫn Hollow Knight chính thức của Archipelago](https://archipelago.gg/tutorial/Hollow%20Knight/setup_en)
- [Lumafly GitHub Releases](https://github.com/TheMulhima/Lumafly/releases)
- [Danh mục mod và dependencies của Hollow Knight Modding](https://github.com/hk-modding/modlinks)
