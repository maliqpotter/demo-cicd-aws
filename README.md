# CI/CD Demo di AWS: GitHub → CodePipeline → CodeBuild → ECR → ECS Fargate

Setiap **push ke branch `main`** otomatis menjalankan pipeline:

```
git push → [CodePipeline] Source (GitHub) → Build (CodeBuild: test, build, push ke ECR)
                          → Approve (manual) → Deploy (ECS rolling update)
```

> **Status uji:** demo ini sudah berhasil dijalankan di akun AWS pada **26 Desember 2026**. AWS, GitHub, dan tool yang dipakai (CodePipeline, CodeBuild, ECS, AWS CLI, GitHub App) terus berubah, jadi jika ada pembaruan, kemungkinan langkah atau template di sini perlu disesuaikan. Lakukan dry-run satu kali di akun sandbox sebelum kelas.

## Prasyarat
- Akun AWS **sandbox** dengan akses admin. Region **Singapore (`ap-southeast-1`)**.
- Akun GitHub dan repo kosong untuk demo ini (`<owner>` = username/organisasi GitHub, `<repo>` = nama repo kamu).
- Semua perintah di **AWS CloudShell** (Docker sudah tersedia).
- Biaya: 1 ALB + 2 task Fargate kecil. Murah jika dihapus di hari yang sama. Jangan dibiarkan menyala.

## Langkah 1: Taruh kode di GitHub (sekali)
```bash
git init -b main && git add -A && git commit -m "initial"
git remote add origin https://github.com/<owner>/<repo>.git
git push -u origin main
```

## Langkah 2: Bootstrap ECR + image awal (±3 menit)
Service ECS butuh image yang sudah ada saat pertama dibuat. Script juga membuat repo ECR dengan tag **immutable** (tidak bisa ditimpa) dan lifecycle policy (simpan 10 image terakhir).
```bash
git clone https://github.com/<owner>/<repo>.git && cd <repo>
export AWS_REGION=ap-southeast-1
./scripts/bootstrap.sh
```

## Langkah 3: Infrastruktur target: ALB + ECS (±4 menit)
```bash
VPC_ID=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
SUBNETS=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC_ID Name=default-for-az,Values=true \
  --query 'Subnets[].SubnetId' --output text | tr '\t' ',')
aws cloudformation deploy --stack-name cicd-demo-infra --template-file cfn/01-infra.yaml \
  --capabilities CAPABILITY_IAM --parameter-overrides VpcId=$VPC_ID SubnetIds=$SUBNETS
APP_URL=$(aws cloudformation describe-stacks --stack-name cicd-demo-infra \
  --query "Stacks[0].Outputs[?OutputKey=='AppUrl'].OutputValue" --output text)
curl $APP_URL      # Hello from CI/CD demo | version=v1 | instance=...
```
Aplikasi sudah hidup **sebelum** ada pipeline.

## Langkah 4: Pasang pipeline (±2 menit)
```bash
aws cloudformation deploy --stack-name cicd-demo-pipeline --template-file cfn/02-pipeline.yaml \
  --capabilities CAPABILITY_IAM --parameter-overrides GitHubRepo=<owner>/<repo>
```
**Authorize koneksi GitHub (manual, sekali):**
1. Console > **Developer Tools > Settings > Connections**.
2. Pilih `cicd-demo-github-2` (status *Pending*), **Update pending connection**.
3. Klik **Install a new app**, pilih akun GitHub pemilik repo, lalu di **Repository access** pilih repo demo ini. **Authorize saja tidak cukup**: tanpa instalasi ini, push tidak akan memicu pipeline.
4. Status jadi *Available*. Cek di `https://github.com/settings/installations`: **AWS Connector for GitHub** harus muncul di *Installed GitHub Apps*.

Eksekusi pertama pipeline gagal di Source karena koneksi belum aktif. Itu normal. Setelah koneksi *Available*, buka **CodePipeline > cicd-demo > Release change**.

## Langkah 5: Momen utama: commit memicu pipeline
1. Ubah teks di `app/main.go` (opsional: ubah `VERSION` jadi `v2`). Versi yang tampil = isi `VERSION` + 7 karakter commit, mis. `v1-a1b2c3d`, jadi setiap commit terlihat berbeda.
2. `git commit -am "v2" && git push`.
3. Buka **CodePipeline > cicd-demo** dan lihat tahapnya jalan sendiri:
   - **Source**: kode terambil dari GitHub.
   - **Build**: *Details* menampilkan log CodeBuild (`go test`, `docker build`, `docker push`).
   - **Approve**: pipeline berhenti. Klik **Review**, lalu **Approve**.
   - **Deploy**: ECS menjalankan task baru dan mematikan task lama.
4. Pantau pergantian versi:
```bash
./scripts/watch.sh $APP_URL 60 2
```
Hitungan jawaban bergeser dari versi lama ke versi baru selama rolling update. Script ini jalan di bash 3.2 (macOS) maupun CloudShell.

## Langkah 6: Demo CI gagal
Ubah `want 200` jadi `want 201` di `app/main_test.go`, commit, push. Stage **Build** merah di step test (`docker build --target test`), pipeline berhenti, tidak ada image dan tidak ada deploy. Kembalikan setelah demo.

## Langkah 7: Rollback
- Otomatis: **deployment circuit breaker** ECS membatalkan rilis yang tidak sehat dan kembali ke versi lama.
- Manual: `git revert` lalu push, atau:
```bash
aws ecs list-task-definitions --family-prefix cicd-demo --sort DESC --max-items 3
aws ecs update-service --cluster cicd-demo --service cicd-demo-svc --task-definition cicd-demo:<REVISI_SEBELUMNYA>
```

## Cleanup (urutan penting)
```bash
./scripts/cleanup.sh
```
Mengosongkan bucket artifact, menghapus stack pipeline, stack infra, lalu repo ECR. Opsional: hapus AWS Connector di **GitHub > Settings > Applications**.

## Troubleshooting
| Gejala | Solusi |
|---|---|
| Stack infra gagal "image not found" | Langkah 2 belum selesai atau region berbeda |
| Push tidak memicu pipeline (padahal *Release change* jalan) | AWS Connector for GitHub belum ter-install di akun/repo (hanya authorized). Deploy ulang stack pipeline dengan `ConnectionName=<nama-baru>` (mis. `cicd-demo-github-3`), lalu ulangi langkah install di atas |
| Pipeline gagal di Source | Koneksi GitHub masih *Pending*. Authorize, lalu *Release change* |
| Build gagal `Cannot connect to the Docker daemon` | Project CodeBuild harus `PrivilegedMode: true` (sudah di template) |
| Update stack infra tidak mengganti image | Setelah pipeline jalan, task definition dikelola pipeline. Jangan update stack infra untuk ganti image |
| Build gagal `tag invalid: ... immutable` | Tag yang sama sudah ada di ECR. Buildspec melewati push jika tag ada; pastikan role CodeBuild punya `ecr:DescribeImages` (sudah di template) |
| Stack pipeline gagal `No export named cicd-demo-infra-TaskExecutionRoleArn` | Stack infra belum dibuat, atau namanya beda. Set parameter `InfraStackName` |
| Hapus stack pipeline gagal | Bucket artifact belum kosong. Jalankan ulang `cleanup.sh` |

## Keamanan
- ALB terbuka ke internet lewat HTTP (tanpa HTTPS), hanya untuk demo. Hapus setelah selesai.
- Tidak ada access key di pipeline; akses lewat IAM role.
- Role pipeline hanya boleh meng-update service ECS demo dan hanya boleh `PassRole` ke role eksekusi task.
