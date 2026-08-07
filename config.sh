#!/usr/bin/env bash
# Shared configuration for AgentCore Gateway MCP deployment

# AWS — derived from CLI; region can be overridden via env or --region flag
export AWS_REGION="${AWS_REGION:-$(aws configure get region 2>/dev/null || echo "us-east-1")}"
export AWS_ACCOUNT_ID="${AWS_ACCOUNT_ID:-$(aws sts get-caller-identity --query Account --output text)}"
export STACK_NAME="sdc-coding-agents-infra"

echo "Reading stack outputs..."
CFN_OUTPUTS=$(aws cloudformation describe-stacks \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}" \
    --query "Stacks[0].Outputs" \
    --output json)

get_output() {
    echo "${CFN_OUTPUTS}" | python3 -c "
import json, sys
outputs = json.load(sys.stdin)
for o in outputs:
    if o['OutputKey'] == '$1':
        print(o['OutputValue'])
        break
"
}

export VPC_ID=$(get_output VpcId)
export PRIVATE_SUBNET_1=$(get_output PrivateSubnet1Id)
export PRIVATE_SUBNET_2=$(get_output PrivateSubnet2Id)
export SECURITY_GROUP_ID=$(get_output SecurityGroupId)

# Naming
export PROJECT_NAME="github-mcp"
export RUNTIME_NAME="${PROJECT_NAME//-/_}_runtime"
export GATEWAY_NAME="${PROJECT_NAME}-gateway"
export ECR_REPO_NAME="${PROJECT_NAME}"
export IAM_ROLE_NAME="agentcore-${PROJECT_NAME}-role"

# Container
export APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/app" && pwd)"
export ECR_URI="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPO_NAME}"

# AgentCore Runtime config
export RUNTIME_PROTOCOL="MCP"
export RUNTIME_NETWORK_CONFIG='{
  "networkMode": "VPC",
  "networkModeConfig": {
    "securityGroups": ["'"${SECURITY_GROUP_ID}"'"],
    "subnets": ["'"${PRIVATE_SUBNET_1}"'","'"${PRIVATE_SUBNET_2}"'"]
  }
}'

export RUNTIME_PYTHON_VERSION="PYTHON_3_13"
export RUNTIME_IDLE_TIMEOUT=600
export RUNTIME_MAX_LIFETIME=3300

# Gateway config (inbound = IAM)
export GATEWAY_AUTH_TYPE="AWS_IAM"

# GitHub App credentials (stored in Secrets Manager)
# ARN is set by deploy-credential.sh and saved to state
export GITHUB_APP_SECRET_ARN=${GITHUB_APP_SECRET_ARN:-}
export GITHUB_API=${GITHUB_API:-"https://api.github.com"}

# State file (tracks deployed resource IDs for teardown)
export STATE_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/.deployed-state.json"

# Helper: read a value from state file
state_get() {
  local key="$1"
  if [[ -f "$STATE_FILE" ]]; then
    jq -r ".${key} // empty" "$STATE_FILE"
  fi
}

# Helper: write a value to state file
state_set() {
  local key="$1" value="$2"
  if [[ ! -f "$STATE_FILE" ]]; then
    echo '{}' > "$STATE_FILE"
  fi
  local tmp=$(jq --arg k "$key" --arg v "$value" '.[$k] = $v' "$STATE_FILE")
  echo "$tmp" > "$STATE_FILE"
}
