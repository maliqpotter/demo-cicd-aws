#!/usr/bin/env bash
# Hapus semua resource demo AWS (jalankan di CloudShell).
set -uo pipefail
REGION="${AWS_REGION:-ap-southeast-1}"
REPO="${ECR_REPO:-cicd-demo}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"

# Bucket artifact harus dikosongkan dulu, kalau tidak stack gagal dihapus
aws s3 rm "s3://cicd-demo-artifacts-${ACCOUNT}-${REGION}" --recursive --region "$REGION"
aws cloudformation delete-stack --stack-name cicd-demo-pipeline --region "$REGION"
aws cloudformation wait stack-delete-complete --stack-name cicd-demo-pipeline --region "$REGION"
aws cloudformation delete-stack --stack-name cicd-demo-infra --region "$REGION"
aws cloudformation wait stack-delete-complete --stack-name cicd-demo-infra --region "$REGION"
aws ecr delete-repository --repository-name "$REPO" --force --region "$REGION"
echo "Cek sisa: aws cloudformation list-stacks --stack-status-filter DELETE_FAILED --region $REGION"
