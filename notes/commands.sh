#!/usr/bin/env bash
# ============================================================================
# EC2 + Docker bootstrap helpers for the SCD-on-Snowflake project.
#
# Replace the placeholders below (or export the variables in your shell)
# before running any of the commands. None of the values are baked in.
#
#   PEM_FILE    Path to the SSH private key downloaded from Terraform.
#   EC2_HOST    Public DNS or IP of the EC2 instance.
#   EC2_USER    Login user (Amazon Linux 2 = ec2-user).
# ============================================================================

# ---- 0. Configuration ------------------------------------------------------
PEM_FILE="${PEM_FILE:-../terraform/ec2-scd-warehousing-us-west-2-tf.pem}"
EC2_HOST="${EC2_HOST:-<ec2-public-dns>}"
EC2_USER="${EC2_USER:-ec2-user}"

# ---- 1. Connect to the EC2 instance ---------------------------------------
# Plain SSH session
ssh -i "$PEM_FILE" "$EC2_USER@$EC2_HOST"

# SSH with all UI ports tunnelled to localhost
ssh -i "$PEM_FILE" "$EC2_USER@$EC2_HOST" \
    -L 2080:localhost:2080  `# NiFi`        \
    -L 2081:localhost:2041                  \
    -L 4141:localhost:4141                  \
    -L 4888:localhost:4888  `# JupyterLab`  \
    -L 8050:localhost:8050

# ---- 2. Copy the docker-compose stack to EC2 ------------------------------
scp -i "$PEM_FILE" -r ../docker_exp "$EC2_USER@$EC2_HOST:/home/$EC2_USER/docker_exp"

# ---- 3. Install Docker + Docker Compose on the host ------------------------
# Run these on the EC2 host after SSH-ing in.
sudo yum update -y
sudo yum install -y docker libxcrypt-compat
sudo curl -L "https://github.com/docker/compose/releases/download/1.29.1/docker-compose-$(uname -s)-$(uname -m)" \
    -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose
sudo gpasswd -a "$USER" docker
newgrp docker
sudo systemctl start docker
# sudo systemctl stop docker   # to stop the daemon

# ---- 4. Run the containers -------------------------------------------------
cd ~/docker_exp
docker-compose up -d
docker ps

# Open a shell inside the NiFi container (data is in /opt/workspace/nifi/data/)
docker exec -i -t nifi bash

# ---- 5. Local UI endpoints (after SSH port-forward is up) ------------------
# JupyterLab : http://localhost:4888/lab
# NiFi       : http://localhost:2080/nifi/
