#!/usr/bin/env bash
# Jalankan SEKALI di AWS CloudShell (dari ROOT repo): buat repo ECR + push image awal (v1).
# Perlu karena service ECS butuh image yang sudah ada saat pertama dibuat.
set -euo pipefail
REGION="${AWS_REGION:-ap-southeast-1}"
REPO="${ECR_REPO:-cicd-demo}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
REGISTRY="${ACCOUNT}.dkr.ecr.${REGION}.amazonaws.com"

# Tag immutable (tidak bisa ditimpa) + scan saat push
aws ecr describe-repositories --repository-names "$REPO" --region "$REGION" >/dev/null 2>&1 || \
  aws ecr create-repository --repository-name "$REPO" --region "$REGION" \
    --image-tag-mutability IMMUTABLE \
    --image-scanning-configuration scanOnPush=true >/dev/null

# Simpan hanya 10 image terakhir supaya repo tidak membengkak
aws ecr put-lifecycle-policy --repository-name "$REPO" --region "$REGION" --lifecycle-policy-text '{
  "rules": [{"rulePriority": 1, "description": "keep last 10",
    "selection": {"tagStatus": "any", "countType": "imageCountMoreThan", "countNumber": 10},
    "action": {"type": "expire"}}]}' >/dev/null

if aws ecr describe-images --repository-name "$REPO" --image-ids imageTag=v1 --region "$REGION" >/dev/null 2>&1; then
  echo "Image v1 sudah ada, dilewati."
else
  aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY"
  docker build --build-arg VERSION=v1 -t "${REGISTRY}/${REPO}:v1" app
  docker push "${REGISTRY}/${REPO}:v1"
fi
echo "Image awal: ${REGISTRY}/${REPO}:v1"
