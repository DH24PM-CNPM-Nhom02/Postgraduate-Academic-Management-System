# Hướng dẫn triển khai hệ thống PAMS trên VPS của trường

**Hệ thống quản lý học vụ của học viên sau đại học (PAMS)** Nhóm 02 – Lớp DH24PM, Đại học An Giang · Phiên bản tài liệu 1.2 · Ngày 18/12/2026 · Đối tượng đọc: Phó trưởng phòng Đào tạo, Trưởng ngành Kỹ thuật phần mềm và người quản trị VPS của trường.

> **Cách đọc tài liệu.** Các mục đánh dấu **\[Cần xác nhận\]** là thông tin nhóm chưa có đủ (do nhà trường chưa cung cấp hoặc cần nhóm Backend kiểm tra lại). Danh sách đầy đủ nằm ở Phụ lục C.

## Mục lục

1. Tổng quan hệ thống
2. Yêu cầu và những thông tin cần chuẩn bị
3. Chuẩn bị máy chủ Ubuntu
4. Cấu trúc thư mục và biến môi trường
5. Triển khai lần đầu
6. Cấu hình tên miền, Nginx và HTTPS
7. Sao lưu và phục hồi dữ liệu
8. Cập nhật phiên bản
9. Quay lui (rollback)
10. Xử lý lỗi thường gặp
11. CI/CD và mối liên hệ với VPS của trường
12. Phụ lục A: Bảng lệnh nhanh · B: Checklist bàn giao · C: Mục cần xác nhận

## 1. Tổng quan hệ thống

PAMS gồm các thành phần sau, tất cả chạy bằng Docker và nối với nhau qua một mạng Docker riêng tên `pams-network`:

| Thành phần | Công nghệ | Cổng nội bộ | Vai trò |
| --- | --- | --- | --- |
| Frontend | Next.js | 3000 | Giao diện web cho Ban đào tạo, giảng viên, học viên |
| API Gateway | NestJS | 8080 | Cổng vào duy nhất của API, định tuyến tới các service |
| auth-service | NestJS | 3001 | Đăng nhập, phân quyền |
| phd-service | NestJS | 3002 | Nghiệp vụ học vụ, tiến trình nghiên cứu |
| document-service | NestJS | 3003 | Quản lý tài liệu, lưu file lên SeaweedFS |
| notification-service | NestJS | 3004 | Thông báo |
| MariaDB | MariaDB 11.4 | 3306 | Cơ sở dữ liệu (4 database & 4 user riêng: auth\_db, phd\_db, document\_db, notification\_db) |
| SeaweedFS | SeaweedFS 4.48 (chế độ `mini`) | 8333 (S3, chỉ nội bộ Docker) | Lưu trữ file tài liệu, tương thích S3 |
| Nginx | Nginx (cài trực tiếp trên máy) | 80/443 | Cổng vào từ Internet, HTTPS |

**Luồng truy cập:** Người dùng → Nginx (80/443) → Frontend (`/`) hoặc API Gateway (`/api/v1/`) → các service → MariaDB và SeaweedFS.

**Nguyên tắc triển khai:** chỉ Nginx được mở ra ngoài. Mọi cổng còn lại chỉ nghe trên `127.0.0.1` hoặc trong mạng Docker, để giảm rủi ro bảo mật.

**Phương án máy chủ:** mặc định tài liệu này dùng **một VPS chạy tất cả**. Nếu trường muốn tách riêng máy cho cơ sở dữ liệu, xem mục 4.4.

## 2. Yêu cầu và những thông tin cần chuẩn bị

### 2.1 Yêu cầu máy chủ (đề xuất)

| Hạng mục | Mức khuyến nghị ban đầu |
| --- | --- | --- |
| CPU | 4 nhân |
| RAM | 8 GB |
| Ổ đĩa | 100 GB trở lên (tài liệu tải lên và bản sao lưu tăng dần) |
| Hệ điều hành | Ubuntu 24.04 LTS |
| Quyền | Tài khoản có `sudo` |

Đây là cấu hình khuyến nghị ban đầu cho quy mô dự kiến khoảng 300 học viên, chưa được kiểm chứng bằng thử tải. Số người truy cập đồng thời và dung lượng file có thể làm thay đổi nhu cầu tài nguyên; nên theo dõi và thử tải trên VPS thực tế trước khi đưa vào sử dụng chính thức.

### 2.2 Thông tin cần nhà trường cung cấp

- Địa chỉ IP của VPS và tài khoản SSH có quyền `sudo`.
- Tên miền hoặc tên miền phụ do nhà trường cấp (ví dụ `pams.<tên-miền-trường>`), cùng thông tin đầu mối cấu hình DNS.
- HTTPS/chứng chỉ hoặc reverse proxy do bộ phận CNTT của trường quản lý; nhóm triển khai cần nhận URL chính thức và hướng dẫn kết nối proxy tới VPS.
- Các cổng được phép mở ra ngoài và quy định tường lửa của trường. Nếu trường quản lý HTTPS/reverse proxy tập trung, thống nhất cổng nội bộ mà proxy được phép truy cập.
- VPS có truy cập được Internet ra ngoài (để tải Docker và image từ `ghcr.io`) hay không.
- Thông tin tài khoản đọc image (xem mục 5.1) nếu image ở chế độ private.

## 3. Chuẩn bị máy chủ Ubuntu

Tài liệu dùng **Ubuntu 22.04 LTS hoặc 24.04 LTS** (bản hỗ trợ dài hạn, có cập nhật bảo mật). Mọi lệnh bên dưới chạy với tài khoản có quyền `sudo`.

### 3.1 Cập nhật hệ thống và cài công cụ cơ bản

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y ca-certificates curl gnupg git ufw nginx
cat /etc/os-release   # xem phiên bản (jammy = 22.04, noble = 24.04)
```

### 3.2 Cài Docker Engine và Docker Compose

```bash
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker
sudo usermod -aG docker $USER    # đăng xuất rồi đăng nhập lại để có hiệu lực
```

Kiểm tra:

```bash
docker --version
docker compose version
docker run --rm hello-world
```

### 3.3 Tường lửa

```bash
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw enable
sudo ufw status
```

> **Lưu ý quan trọng.** Docker tự thêm luật mạng và **bỏ qua UFW** với các cổng được khai báo dạng `"3001:3001"`. Vì vậy mọi cổng publish phải viết dạng `"127.0.0.1:3001:3001"` (xem mục 5.3).

### 3.4 Tạo mạng Docker dùng chung

Các file compose khai báo mạng `pams-network` là mạng ngoài (`external`), nên phải tạo trước, chỉ một lần:

```bash
docker network create pams-network
```

## 4. Cấu trúc thư mục và biến môi trường

### 4.1 Cấu trúc thư mục đề xuất

```
/opt/pams/
├── src/          # mã nguồn (git clone), chứa sẵn các file compose và Dockerfile
├── db/           # .env MariaDB
├── seaweedfs/    # .env và thư mục data/ lưu file SeaweedFS
├── backend/      # .env các microservice Backend
├── app/          # .env API Gateway và Frontend
├── backups/      # bản sao lưu cơ sở dữ liệu và SeaweedFS
└── deploy-history.log   # nhật ký các phiên bản đã triển khai
```

```bash
sudo mkdir -p /opt/pams/{src,db,seaweedfs/data,backend,app,backups}
sudo chown -R $USER:$USER /opt/pams
cd /opt/pams && git clone https://github.com/DH24PM-CNPM-Nhom02/Postgraduate-Academic-Management-System.git src
cp /opt/pams/src/deploy/mariadb/env.example /opt/pams/db/.env
cp /opt/pams/src/deploy/seaweedfs/env.example /opt/pams/seaweedfs/.env
cp /opt/pams/src/deploy/app/env.example /opt/pams/app/.env
touch /opt/pams/backend/.env
chmod 600 /opt/pams/db/.env /opt/pams/seaweedfs/.env /opt/pams/app/.env /opt/pams/backend/.env
```

Điền mật khẩu riêng, mạnh vào các file `.env`:
- **MariaDB (`/opt/pams/db/.env`):** tạo `MARIADB_ROOT_PASSWORD` riêng và 4 mật khẩu ứng dụng (`AUTH_DB_PASSWORD`, `PHD_DB_PASSWORD`, `DOCUMENT_DB_PASSWORD`, `NOTIFICATION_DB_PASSWORD`), mỗi mật khẩu dùng `openssl rand -hex 24` (chỉ gồm chữ và số để đưa vào chuỗi URL không bị lỗi ký tự đặc biệt). Dùng đúng 4 mật khẩu này trong 4 URL ở `/opt/pams/backend/.env` với 4 user tương ứng (`auth_user`, `phd_user`, `document_user`, `notification_user`).
- **SeaweedFS (`/opt/pams/seaweedfs/.env`):** đặt `AWS_ACCESS_KEY_ID` (`openssl rand -hex 12`), `AWS_SECRET_ACCESS_KEY` (`openssl rand -hex 32`), `S3_BUCKET=pams-documents` và giữ `SEAWEED_DATA_DIR=/opt/pams/seaweedfs/data`. Sang `/opt/pams/backend/.env`, gán `SEAWEED_S3_ACCESS_KEY` bằng `AWS_ACCESS_KEY_ID`, `SEAWEED_S3_SECRET_KEY` bằng `AWS_SECRET_ACCESS_KEY`, và `SEAWEED_S3_BUCKET` bằng `S3_BUCKET`.

Repository đã có sẵn compose production tại `backend/docker-compose.prod.yml` (Backend), `deploy/app/docker-compose.app.yml` (Gateway & Frontend), `deploy/mariadb/docker-compose.prod.yml` và `deploy/seaweedfs/docker-compose.prod.yml`, cùng script khởi tạo DB tại `deploy/mariadb/init/01-create-databases.sh`. Giữ checkout ở `/opt/pams/src` để đường dẫn mount trong compose hoạt động đúng.

### 4.2 Biến môi trường Backend (`/opt/pams/backend/.env`)

Tuyệt đối **không** đưa file `.env` lên GitHub. Sau khi tạo, chạy `chmod 600 .env`.

| Biến | Ý nghĩa | Ghi chú |
| --- | --- | --- |
| `IMAGE_TAG` | Phiên bản image cần chạy | Là mã commit (SHA) của GitHub, xem mục 8 |
| `AUTH_DATABASE_URL`, `PHD_DATABASE_URL`, `DOCUMENT_DATABASE_URL`, `NOTIFICATION_DATABASE_URL` | Chuỗi kết nối tới từng database | Dùng host `postgraduate-mariadb` và 4 user riêng: `mysql://auth_user:<AUTH_DB_PASSWORD>@postgraduate-mariadb:3306/auth_db` (tương tự `phd_user`/`phd_db`, `document_user`/`document_db`, `notification_user`/`notification_db`) |
| `SEED_ADMIN_PASSWORD` | Mật khẩu tài khoản `admin` (`username: admin`) tạo lúc khởi tạo dữ liệu | Đặt mật khẩu riêng, mạnh; seed hiện không bắt buộc đổi ở lần đăng nhập đầu nên cần bàn giao và đổi ngay sau khi đăng nhập |
| `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET` | Khóa ký token đăng nhập | Chuỗi ngẫu nhiên dài (`openssl rand -base64 48`), hai khóa khác nhau, trùng với `/opt/pams/app/.env` |
| `JWT_ACCESS_EXPIRES`, `JWT_REFRESH_EXPIRES` | Thời hạn token | Mặc định 15m và 7d |
| `SEAWEED_S3_ENDPOINT`, `SEAWEED_S3_BUCKET`, `SEAWEED_S3_ACCESS_KEY`, `SEAWEED_S3_SECRET_KEY`, `SEAWEED_S3_REGION` | Kết nối kho lưu file | `http://seaweedfs:8333`, bucket và key lấy từ `/opt/pams/seaweedfs/.env`, region `us-east-1` |
| `PERMISSION_CACHE_TTL_MS` | Thời gian cache phân quyền (mili giây) | Dùng cho API Gateway |

Tạo khóa bí mật cho JWT (`JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`) và `AUTH_SECRET`:

```bash
openssl rand -base64 48
```

Tạo mật khẩu cho 4 database (chỉ gồm chữ và số để dùng trực tiếp trong chuỗi URL):

```bash
openssl rand -hex 24
```

Script `deploy/mariadb/init/01-create-databases.sh` tự động tạo 4 database và 4 user riêng biệt (`auth_user`, `phd_user`, `document_user`, `notification_user`), mỗi user chỉ có quyền trên đúng database của mình. Script khởi tạo MariaDB chỉ chạy khi volume dữ liệu còn trống; đổi mật khẩu sau này cần cập nhật user trong MariaDB và sửa `.env` Backend. Đặt quyền `chmod 600` cho các file `.env`.

Kiểm tra nhanh 4 chuỗi kết nối trong `/opt/pams/backend/.env` trước khi chạy Backend (đảm bảo đúng host `postgraduate-mariadb` và đúng cổng `3306`, tránh gõ nhầm như `:336`):

```bash
grep '_DATABASE_URL=' /opt/pams/backend/.env
```

### 4.3 Biến môi trường Frontend

| Biến | Giá trị trên VPS trường | Thời điểm áp dụng |
| --- | --- | --- |
| `NEXT_PUBLIC_API_URL` | `https://<tên-miền>/api/v1` | **Lúc build image** (build-arg), đổi giá trị phải build lại |
| `API_INTERNAL_URL` | `http://api-gateway:8080/api/v1` | Lúc chạy |
| `AUTH_URL` và `NEXTAUTH_URL` | `https://<tên-miền>` | Lúc chạy; file mẫu hiện dùng localhost cho môi trường phát triển |
| `AUTH_SECRET` | Chuỗi ngẫu nhiên (`openssl rand -base64 32`) | Lúc chạy; bắt buộc đặt giá trị riêng khi triển khai |
| `AUTH_TRUST_HOST` | `true` | Lúc chạy |

> **Vì sao phải build Frontend trên VPS?** Workflow hiện tại chưa build/push image Frontend. Ngoài ra, Next.js ghi sẵn `NEXT_PUBLIC_API_URL` vào mã khi build. Do đó hướng dẫn yêu cầu build Frontend trên VPS từ mã nguồn với URL của trường (mục 5.5). Có thể chuyển việc này sang CI sau khi nhóm bổ sung pipeline build image phù hợp.

### 4.4 Tách máy cơ sở dữ liệu (tùy chọn)

Nếu trường dùng hai máy (một cho ứng dụng, một cho DB), chỉ cần: (1) chạy compose MariaDB ở máy DB; (2) trong compose đó publish cổng dạng `"<IP-nội-bộ-máy-DB>:3306:3306"`; (3) sửa host trong 4 biến `*_DATABASE_URL` thành IP nội bộ đó; (4) chỉ cho phép máy ứng dụng truy cập cổng 3306 (`sudo ufw allow from <IP-máy-ứng-dụng> to any port 3306`). Cổng 3306 **không** được mở ra Internet.

## 5. Triển khai lần đầu

Thực hiện theo đúng thứ tự: **MariaDB → SeaweedFS → Backend → khởi tạo dữ liệu → API Gateway và Frontend → Nginx**.

### 5.1 Đăng nhập kho image (`ghcr.io`)

Image Backend nằm tại `ghcr.io/dh24pm-cnpm-nhom02/` (danh sách: trang Packages của tổ chức GitHub DH24PM-CNPM-Nhom02). Các image đang ở chế độ **private**, nên cần một Personal Access Token (classic) chỉ có quyền `read:packages`:

```bash
echo "<TOKEN>" | docker login ghcr.io -u <tên-tài-khoản-github> --password-stdin
```

Token do nhóm phát triển tạo bằng tài khoản có quyền đọc các package của tổ chức (nếu tổ chức bật SSO, cấp quyền SSO cho token), đặt ngày hết hạn và bàn giao riêng cho người quản trị VPS. Không ghi token vào tài liệu và không đưa lên GitHub. Chỉ cần đăng nhập một lần, thông tin được lưu trên máy; khi token hết hạn, tạo token mới và chạy lại lệnh trên.

### 5.2 Khởi động MariaDB và SeaweedFS

**MariaDB**. Compose production nằm tại `/opt/pams/src/deploy/mariadb/docker-compose.prod.yml`; dùng MariaDB `11.4`, volume bền vững `pams_mariadb_data`, healthcheck, giới hạn RAM `600m` và chỉ publish cổng quản trị trên `127.0.0.1:3306`. Script `deploy/mariadb/init/01-create-databases.sh` tự động tạo 4 database và 4 user riêng khi volume mới được tạo.

```bash
docker network create pams-network  # chỉ chạy một lần; bỏ qua nếu mạng đã tồn tại
docker compose -p pams-db --env-file /opt/pams/db/.env -f /opt/pams/src/deploy/mariadb/docker-compose.prod.yml up -d
docker compose -p pams-db --env-file /opt/pams/db/.env -f /opt/pams/src/deploy/mariadb/docker-compose.prod.yml ps
docker exec -it postgraduate-mariadb mariadb -uroot -p -e "SHOW DATABASES;" # nhập MARIADB_ROOT_PASSWORD khi được hỏi
```

Kết quả cần có bốn database: `auth_db`, `phd_db`, `document_db`, `notification_db`. Script init chỉ chạy khi volume dữ liệu còn trống. Bốn mật khẩu trong `/opt/pams/db/.env` (`AUTH_DB_PASSWORD`, `PHD_DB_PASSWORD`, `DOCUMENT_DB_PASSWORD`, `NOTIFICATION_DB_PASSWORD`) phải trùng với bốn URL database ở `/opt/pams/backend/.env`.

**SeaweedFS**. Compose production nằm tại `/opt/pams/src/deploy/seaweedfs/docker-compose.prod.yml`; chạy `mini -dir=/data`, lưu dữ liệu tại `/opt/pams/seaweedfs/data` (qua biến `SEAWEED_DATA_DIR`), và chỉ mở cổng `8333` nội bộ trong mạng `pams-network`.

```bash
docker compose -p pams-seaweedfs --env-file /opt/pams/seaweedfs/.env -f /opt/pams/src/deploy/seaweedfs/docker-compose.prod.yml up -d
docker compose -p pams-seaweedfs --env-file /opt/pams/seaweedfs/.env -f /opt/pams/src/deploy/seaweedfs/docker-compose.prod.yml ps
docker compose -p pams-seaweedfs --env-file /opt/pams/seaweedfs/.env -f /opt/pams/src/deploy/seaweedfs/docker-compose.prod.yml logs --tail 30
```

Trong `/opt/pams/backend/.env`, đặt `SEAWEED_S3_ENDPOINT=http://seaweedfs:8333`, `SEAWEED_S3_BUCKET=pams-documents` (trùng `S3_BUCKET`), và sao chép `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` từ `/opt/pams/seaweedfs/.env` sang `SEAWEED_S3_ACCESS_KEY` / `SEAWEED_S3_SECRET_KEY`. Cổng `8333` chỉ dùng bên trong mạng Docker `pams-network`.

### 5.3 Khởi động Backend

File `backend/docker-compose.prod.yml` đã khóa cổng các service (`3001`–`3004`) về `127.0.0.1` để không lộ ra ngoài Internet. Lấy mã phiên bản (SHA) mới nhất trong tab **Actions** của repository (workflow *Build Image* thành công) hoặc bằng lệnh:

```bash
cd /opt/pams/src && git pull && git rev-parse HEAD
```

> **Lưu ý về `IMAGE_TAG`:** Phải dùng đúng mã commit (SHA) đã chạy thành công workflow *Build Image* trên tab **Actions**. Nếu commit `HEAD` chỉ sửa tài liệu hoặc workflow *Build Image* chưa chạy xong, tag đó chưa có trên `ghcr.io` và Docker sẽ báo lỗi `denied`.

```bash
# Đặt IMAGE_TAG=<SHA> trong /opt/pams/backend/.env
COMPOSE_BE="docker compose -p pams-backend --env-file /opt/pams/backend/.env -f /opt/pams/src/backend/docker-compose.prod.yml"
$COMPOSE_BE pull
$COMPOSE_BE up -d
$COMPOSE_BE ps
```

### 5.4 Khởi tạo dữ liệu (chỉ lần đầu)

Tạo bảng và nạp dữ liệu mẫu (tài khoản `admin`) bằng dịch vụ `db-init`:

```bash
$COMPOSE_BE --profile init pull db-init
$COMPOSE_BE --profile init run --rm db-init
```

> **Cảnh báo.** `db-init` dùng `prisma db push`. Chỉ chạy ở lần triển khai đầu tiên, hoặc khi nhóm phát triển yêu cầu rõ ràng sau khi đã sao lưu (mục 7). Chạy lại tùy tiện khi cấu trúc bảng thay đổi có thể làm mất dữ liệu. Dấu hiệu chưa khởi tạo: log báo lỗi `TableDoesNotExist`. Nếu `db-init` lỗi giữa chừng do sai `.env` (ví dụ sai cổng `3306`), sau khi sửa `/opt/pams/backend/.env` cần chạy lại `$COMPOSE_BE up -d` để các container nhận cấu hình mới rồi mới chạy lại `db-init`.

### 5.5 Build và chạy API Gateway và Frontend

Hai thành phần này **chưa có image trên `ghcr.io`** (workflow *Build Image* chỉ đẩy 4 service và `db-init`), nên build tại chỗ từ mã nguồn. **\[Cần xác nhận\]** với nhóm Backend: cấu hình biến môi trường thực tế của `api-gateway` (nếu đang chạy trên Render).

```bash
cd /opt/pams/src
SHA=$(git rev-parse HEAD)

# API Gateway: dùng stage runtime của backend/Dockerfile
docker build --target runtime --build-arg APP_NAME=api-gateway \
  -t pams-api-gateway:$SHA backend

# Frontend: NEXT_PUBLIC_API_URL phải là địa chỉ công khai của trường
docker build --target runtime \
  --build-arg NEXT_PUBLIC_API_URL=https://<tên-miền>/api/v1 \
  -t pams-frontend:$SHA frontend
```

Compose đã có sẵn tại `/opt/pams/src/deploy/app/docker-compose.app.yml`. Điền `IMAGE_TAG=<SHA>` (trùng với tag `$SHA` vừa build ở trên), `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET` (khớp với `/opt/pams/backend/.env`), `AUTH_URL=https://<tên-miền>`, `NEXTAUTH_URL=https://<tên-miền>`, `AUTH_TRUST_HOST=true` và `AUTH_SECRET` vào `/opt/pams/app/.env`. Kiểm tra lại hai image vừa build trước khi khởi động với project name riêng `pams-app`:

```bash
docker images | grep pams-   # bảo đảm đã có pams-api-gateway:$SHA và pams-frontend:$SHA
COMPOSE_APP="docker compose -p pams-app --env-file /opt/pams/app/.env -f /opt/pams/src/deploy/app/docker-compose.app.yml"
$COMPOSE_APP up -d
curl -s http://127.0.0.1:8080/api/v1/ping    # Gateway kiểm tra kết nối tới các service; xem JSON để xác nhận kết quả
curl -s http://127.0.0.1:8080/api/v1/health # endpoint health của Gateway
curl -sI http://127.0.0.1:3000 | head -1     # Frontend trả về HTTP 200
```

> **Lưu ý.** Ở bước này chỉ kiểm tra nội bộ bằng `curl` như trên; chỉ mở trình duyệt đăng nhập sau khi đã cấu hình xong Nginx và HTTPS ở mục 6.2–6.3 (vì `AUTH_URL` đang đặt `https://`).

Ghi nhật ký phiên bản: `echo "$(date -Is) $SHA" >> /opt/pams/deploy-history.log`.

## 6. Cấu hình tên miền, Nginx và HTTPS

### 6.1 Tên miền

Nhà trường tạo bản ghi DNS loại **A** trỏ `pams.<tên-miền-trường>` về IP của VPS. **\[Cần xác nhận\]** tên miền và người phụ trách DNS của trường.

Nếu chỉ chạy thử nghiệm khi chưa có tên miền:
- **Dùng IP trực tiếp:** đặt `NEXT_PUBLIC_API_URL=http://<IP>/api/v1` và `AUTH_URL=http://<IP>` (truy cập qua HTTP, không có HTTPS), đồng thời đặt `server_name _;` trong Nginx.
- **Dùng Cloudflare Quick Tunnel (khi test trên máy cá nhân sau NAT):** chạy `cloudflared tunnel --url http://127.0.0.1:80` (trên Ubuntu 24.04 nếu cài `cloudflared` báo thiếu `/usr/local/bin`, chạy `sudo mkdir -p /usr/local/bin && sudo dpkg --configure -a`), sau đó lấy URL `https://xxxx.trycloudflare.com` để build Frontend và điền `AUTH_URL`.

### 6.2 Nginx

Quan trọng: Frontend (Auth.js) cũng dùng đường dẫn `/api/auth/...`, vì vậy Nginx chỉ chuyển **`/api/v1/`** sang API Gateway, mọi đường dẫn còn lại sang Frontend. Tạo `/etc/nginx/sites-available/pams`:

```nginx
server {
    listen 80;
    server_name pams.<tên-miền-trường>;
    client_max_body_size 50m;   # giới hạn tải tài liệu lên

    location /api/v1/ {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

```bash
sudo ln -s /etc/nginx/sites-available/pams /etc/nginx/sites-enabled/pams
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
```

### 6.3 HTTPS (Let’s Encrypt)

Yêu cầu: tên miền đã trỏ đúng IP và cổng 80/443 truy cập được từ Internet.

```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d pams.<tên-miền-trường>
sudo certbot renew --dry-run    # kiểm tra tự động gia hạn
```

Sau khi bật HTTPS, bảo đảm `AUTH_URL` và `NEXT_PUBLIC_API_URL` dùng `https://`. Nếu nhà trường đã có chứng chỉ riêng hoặc hệ thống reverse proxy sẵn, bỏ qua bước Certbot và chuyển tiếp `/api/v1/` tới cổng 8080, các đường dẫn còn lại tới cổng 3000 theo mục 6.2. Nếu proxy của trường nằm trên máy khác, đổi `127.0.0.1:` trong compose thành IP nội bộ của VPS và chỉ cho phép máy proxy truy cập hai cổng này. **\[Hỏi nhà trường\]** trường có chứng chỉ riêng hoặc reverse proxy sẵn không.

## 7. Sao lưu và phục hồi dữ liệu

Cần sao lưu hai nơi: **MariaDB** (dữ liệu học vụ) và **SeaweedFS** (file tài liệu tải lên).

### 7.1 Sao lưu MariaDB

Tạo `/opt/pams/backup-db.sh`:

```bash
#!/bin/bash
set -Eeuo pipefail
DIR=/opt/pams/backups
mkdir -p "$DIR"
TMP="$DIR/db-$(date +%F-%H%M).sql.gz.tmp"
OUT="${TMP%.tmp}"
docker exec postgraduate-mariadb sh -c 'exec mariadb-dump -uroot -p"$MARIADB_ROOT_PASSWORD" --all-databases --single-transaction --routines' \
  | gzip > "$TMP"
mv "$TMP" "$OUT"
find "$DIR" -name 'db-*.sql.gz' -mtime +14 -delete   # giữ 14 ngày
```

```bash
chmod +x /opt/pams/backup-db.sh
# Chạy dưới tài khoản thuộc nhóm docker, 2 giờ sáng mỗi ngày (tránh thêm trùng dòng nếu đã cài)
(crontab -l 2>/dev/null | grep -v '/opt/pams/backup-db.sh'; echo "0 2 * * * /opt/pams/backup-db.sh >> /opt/pams/backups/backup.log 2>&1") | crontab -
```

Bản sao lưu nên được chép định kỳ sang một nơi khác ngoài VPS (máy khác của trường hoặc ổ lưu trữ ngoài).

### 7.2 Phục hồi MariaDB

Tạm dừng Backend trước khi phục hồi, nạp dữ liệu rồi khởi động lại:

```bash
docker compose -p pams-backend --env-file /opt/pams/backend/.env -f /opt/pams/src/backend/docker-compose.prod.yml stop
gunzip -c /opt/pams/backups/<file>.sql.gz | docker exec -i postgraduate-mariadb sh -c 'exec mariadb -uroot -p"$MARIADB_ROOT_PASSWORD"'
docker compose -p pams-backend --env-file /opt/pams/backend/.env -f /opt/pams/src/backend/docker-compose.prod.yml start
```

### 7.3 Sao lưu SeaweedFS

Compose lưu dữ liệu tại `/opt/pams/seaweedfs/data`. Dừng SeaweedFS trong thời gian ngắn rồi nén thư mục dữ liệu:

```bash
docker compose -p pams-seaweedfs --env-file /opt/pams/seaweedfs/.env -f /opt/pams/src/deploy/seaweedfs/docker-compose.prod.yml stop seaweedfs
tar czf /opt/pams/backups/seaweed-$(date +%F).tar.gz -C /opt/pams/seaweedfs/data .
docker compose -p pams-seaweedfs --env-file /opt/pams/seaweedfs/.env -f /opt/pams/src/deploy/seaweedfs/docker-compose.prod.yml start seaweedfs
```

Khi khôi phục, dừng SeaweedFS, giải nén bản sao lưu trở lại `/opt/pams/seaweedfs/data`, rồi khởi động lại; nên thực hiện lần đầu trên môi trường thử nghiệm.

## 8. Cập nhật phiên bản

Mỗi lần nhóm phát triển đẩy mã lên nhánh `main` và kiểm thử đạt, hệ thống tự tạo image mới gắn nhãn bằng mã commit (SHA). Quy trình cập nhật:

1. **Sao lưu DB**: `/opt/pams/backup-db.sh`.
2. **Lấy mã phiên bản mới** trong tab Actions (hoặc `cd /opt/pams/src && git pull && git rev-parse HEAD`).
3. **Cập nhật Backend**: đổi `IMAGE_TAG=<SHA mới>` trong `/opt/pams/backend/.env`, rồi chạy (project name `pams-backend` tách biệt nên không ảnh hưởng `api-gateway` và `frontend`):

   ```bash
   COMPOSE_BE="docker compose -p pams-backend --env-file /opt/pams/backend/.env -f /opt/pams/src/backend/docker-compose.prod.yml"
   $COMPOSE_BE pull && $COMPOSE_BE up -d --remove-orphans
   ```
4. **Build lại Gateway và Frontend** theo mục 5.5 với `SHA` mới, đổi `IMAGE_TAG=<SHA mới>` trong `/opt/pams/app/.env`, rồi chạy:

   ```bash
   docker compose -p pams-app --env-file /opt/pams/app/.env -f /opt/pams/src/deploy/app/docker-compose.app.yml up -d
   ```
5. **Kiểm tra**: `docker ps`, `curl http://127.0.0.1:8080/api/v1/ping`, đăng nhập thử trên trình duyệt.
6. **Ghi nhật ký**: `echo "$(date -Is) <SHA>" >> /opt/pams/deploy-history.log`.

Không chạy `db-init` khi cập nhật, trừ khi nhóm phát triển thông báo cấu trúc cơ sở dữ liệu thay đổi.

## 9. Quay lui (rollback)

Nếu phiên bản mới lỗi:

1. Xem phiên bản trước trong `/opt/pams/deploy-history.log`.
2. Đặt lại `IMAGE_TAG=<SHA cũ>` trong cả `/opt/pams/backend/.env` và `/opt/pams/app/.env`.
3. Chạy lại cả hai cụm (image cũ `pams-*:<SHA cũ>` vẫn còn trên máy nên quay lui chỉ mất vài giây):

   ```bash
   docker compose -p pams-backend --env-file /opt/pams/backend/.env -f /opt/pams/src/backend/docker-compose.prod.yml up -d
   docker compose -p pams-app --env-file /opt/pams/app/.env -f /opt/pams/src/deploy/app/docker-compose.app.yml up -d
   ```
4. Nếu bản lỗi đã làm thay đổi cấu trúc dữ liệu, phục hồi bản sao lưu ở mục 7.2.

> Không dùng `docker image prune -a` hoặc `docker system prune -a`, vì lệnh này xóa các image cũ cần cho việc quay lui. Dùng `docker image prune -f` (chỉ xóa image không còn nhãn) và giữ lại tối thiểu 3 phiên bản gần nhất.

## 10. Xử lý lỗi thường gặp

| Triệu chứng | Nguyên nhân thường gặp | Cách xử lý |
| --- | --- | --- |
| `Set IMAGE_TAG in .env` | Thiếu biến bắt buộc trong `.env` | Bổ sung biến theo mục 4.2, chạy lại |
| `network pams-network declared as external, but could not be found` | Chưa tạo mạng Docker | `docker network create pams-network` |
| `pull access denied` hoặc `unauthorized` (khi pull từ `ghcr.io`) | Chưa đăng nhập `ghcr.io`, token thiếu quyền `read:packages`, hoặc `IMAGE_TAG` là commit chưa có image trên `ghcr.io` | Thực hiện mục 5.1 với token có `read:packages`; kiểm tra tab **Actions** để lấy đúng SHA đã chạy xong *Build Image* |
| `pull access denied for pams-frontend` (hoặc `pams-api-gateway`) | Chưa build image tại chỗ hoặc `IMAGE_TAG` trong `/opt/pams/app/.env` không khớp tag đã build | Kiểm tra `docker images | grep pams-`, build lại ở mục 5.5 và đặt `IMAGE_TAG` khớp `$SHA` |
| Service khởi động rồi dừng, hoặc `db-init` báo `P1001 Can't reach database` | Sai host hoặc sai cổng (ví dụ `:336` thay vì `:3306`) trong `*_DATABASE_URL`, hoặc MariaDB chưa cùng mạng | Dùng host `postgraduate-mariadb:3306`, kiểm tra MariaDB thuộc `pams-network`; nếu vừa sửa `.env` cần chạy lại `$COMPOSE_BE up -d` |
| Log có `TableDoesNotExist` | Chưa khởi tạo dữ liệu | Chạy `db-init` (mục 5.4) |
| Đăng nhập báo `CallbackRouteError` / `Invalid URL` | Sai `AUTH_URL`, `NEXTAUTH_URL` hoặc `API_INTERNAL_URL` | Sửa theo mục 4.3, khởi động lại Frontend |
| Trình duyệt gọi API tới `localhost:8080` | Frontend build với `NEXT_PUBLIC_API_URL` sai | Build lại Frontend (mục 5.5) với địa chỉ đúng |
| Nginx trả về `502 Bad Gateway` | Frontend hoặc Gateway không chạy | `docker ps`, `docker logs pams-frontend` |
| Tải tài liệu lên thất bại | Sai cấu hình SeaweedFS, thiếu bucket, file quá lớn | Kiểm tra `SEAWEED_S3_*`, bucket, `client_max_body_size` |
| Máy báo hết dung lượng | Log, image cũ, bản sao lưu | `df -h`, `docker system df`, xóa bản sao lưu cũ |
| Cổng bị chiếm (`address already in use`) | Dịch vụ khác dùng cổng 80, 3000, 8080 | `sudo ss -tulpn` để tìm tiến trình |
| `permission denied` khi chạy docker | Tài khoản chưa thuộc nhóm `docker` | `sudo usermod -aG docker $USER`, đăng nhập lại |

Xem log: `docker logs --tail 100 <tên-container>`. Khi cần nhóm phát triển hỗ trợ, gửi kèm log và phiên bản (SHA) đang chạy.

## 11. CI/CD và mối liên hệ với VPS của trường

Quy trình tự động hiện có của nhóm gồm ba workflow:

- **CI**: kiểm thử Backend (có MariaDB thử nghiệm) và kiểm tra, build Frontend mỗi lần đẩy mã hoặc tạo pull request.
- **Build Image**: khi CI đạt trên nhánh `main`, build image Backend và đẩy lên `ghcr.io` (nhãn là SHA và `latest`).
- **CD**: tự động deploy lên máy chủ AWS EC2 của nhóm bằng SSH (mở cổng 22 tạm thời cho máy chạy workflow).

Với VPS của trường, **khuyến nghị dùng cách thủ công** ở mục 8 (kéo image về rồi khởi động lại) vì: VPS trường thường nằm sau tường lửa, GitHub không SSH vào được; nhà trường chưa cung cấp quyền truy cập từ bên ngoài; thủ công dễ kiểm soát và phù hợp quy mô 300 học viên. Nếu sau này trường cho phép, có hai hướng tự động hóa: (1) điều chỉnh workflow CD để SSH vào VPS trường; (2) cài *self-hosted runner* trên VPS để kéo và khởi động lại tự động mà không cần mở cổng vào.

Đề xuất cải tiến cho nhóm: thêm `api-gateway` vào danh sách build của workflow *Build Image* để không phải build tại chỗ.

## Phụ lục A. Bảng lệnh nhanh

| Việc cần làm | Lệnh |
| --- | --- |
| Xem container đang chạy | `docker ps` |
| Xem log một service | `docker logs --tail 100 -f pams-auth-service` |
| Khởi động lại một service | `docker restart pams-phd-service` |
| Dừng toàn bộ Backend | `$COMPOSE_BE stop` |
| Kéo image và chạy lại | `$COMPOSE_BE pull && $COMPOSE_BE up -d` |
| Kiểm tra API | `curl http://127.0.0.1:8080/api/v1/ping` |
| Sao lưu DB ngay | `/opt/pams/backup-db.sh` |
| Xem dung lượng Docker | `docker system df` |
| Nạp lại Nginx | `sudo nginx -t && sudo systemctl reload nginx` |

(`$COMPOSE_BE` = `docker compose -p pams-backend --env-file /opt/pams/backend/.env -f /opt/pams/src/backend/docker-compose.prod.yml`.)

## Phụ lục B. Checklist bàn giao

- [ ] VPS truy cập được bằng SSH, tài khoản có `sudo`
- [ ] Docker và Docker Compose cài đặt, `hello-world` chạy được
- [ ] Mạng `pams-network` đã tạo
- [ ] MariaDB chạy, đủ 4 database; SeaweedFS chạy, bucket đã tạo
- [ ] File `.env` đã điền đủ, quyền `600`, không đưa lên GitHub
- [ ] Backend (4 service), Gateway và Frontend ở trạng thái running
- [ ] Đã chạy `db-init` đúng một lần, đăng nhập được bằng tài khoản `admin` và đã đổi mật khẩu ban đầu theo quy trình của trường
- [ ] Nginx và HTTPS hoạt động, các cổng nội bộ không truy cập được từ bên ngoài
- [ ] Lịch sao lưu tự động chạy; đã thử phục hồi một lần
- [ ] Đã ghi nhật ký phiên bản; đã bàn giao tài liệu này và đầu mối liên hệ nhóm phát triển

## Phụ lục C. Các mục cần xác nhận

Phụ lục này dành cho nhóm phát triển: hoàn tất các mục rồi xóa phụ lục trước khi bàn giao cho nhà trường. Các mục về VPS, DNS/proxy và chính sách vận hành do nhà trường/bộ phận CNTT xác nhận; các mục còn lại do nhóm tự kiểm tra.

1. Nhà trường: cấp VPS theo cấu hình khuyến nghị ở mục 2.1 (hoặc thông báo cấu hình thực tế), quyền sudo, chính sách tường lửa và khả năng truy cập Internet.
2. Nhà trường: cấp tên miền/URL chính thức và thông tin kết nối DNS, HTTPS/chứng chỉ hoặc reverse proxy để nhóm cấu hình ứng dụng phía sau proxy.
3. Nhóm/trường: xác nhận mô hình 4 user DB tách biệt (`auth_user`, `phd_user`, `document_user`, `notification_user`) và thông tin kết nối S3 của SeaweedFS đáp ứng chính sách bảo mật; thay toàn bộ giá trị mẫu bằng secret ngẫu nhiên trước khi chạy.
4. Nhóm: seed hiện tạo user `admin` và đặt `mustChangePassword: false`; xác nhận quy trình đổi mật khẩu ban đầu hoặc sửa ứng dụng để bắt buộc đổi. `frontend/next.config.ts` hiện chỉ có cấu hình mặc định, nên Dockerfile chưa cần copy file này để đọc cấu hình tùy chỉnh.
5. Nhóm: tạo token `read:packages` cho ghcr.io và bàn giao riêng cho người quản trị.
6. Nhóm: chạy thử toàn bộ tài liệu này trên một máy Ubuntu sạch trước khi bàn giao; kiểm tra cả phục hồi MariaDB và SeaweedFS.
7. Quy mô dự kiến khoảng 300 học viên; cần làm rõ số người dùng đồng thời và dung lượng file trung bình để thử tải, xác nhận cấu hình tài nguyên.
8. Nhà trường: cho biết chính sách sao lưu và bảo vệ dữ liệu áp dụng cho hệ thống (nếu đã có), ví dụ nơi lưu bản sao lưu, thời gian giữ bản sao và ai được phép truy cập dữ liệu/bản sao lưu. Nếu chưa có quy định riêng, nhóm và trường cần thống nhất phương án trước khi vận hành chính thức.
