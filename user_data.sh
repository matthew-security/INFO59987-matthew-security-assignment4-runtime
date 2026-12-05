#!/bin/bash
# Launch template user_data for Amazon Linux 2023
# Output goes to /var/log/user-data.log so it's easy to check if something fails
exec > >(tee /var/log/user-data.log) 2>&1

REPO_URL="https://github.com/matthew-security/INFO59987-matthew-security-assignment4-runtime.git"

# System Updates
# git added here because Amazon Linux 2023 doesn't come with it
yum update -y
yum install -y docker amazon-cloudwatch-agent git

# Configure System Limits
cat > /etc/security/limits.d/custom.conf <<EOL
*          soft    nproc     2048
*          hard    nproc     4096
*          soft    nofile    4096
*          hard    nofile    8192
EOL

# Install Docker Compose
curl -L "https://github.com/docker/compose/releases/download/v2.18.1/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose

# Create application directory
mkdir -p /opt/application
cd /opt/application

# Clone application repository
git clone "$REPO_URL" .

# The real .env isn't in the repo, so make one from the example
cp .env.example .env

# Docker daemon config has to be in place before Docker starts
mkdir -p /etc/docker
cp config/daemon.json /etc/docker/daemon.json

# Install and Configure Docker
systemctl start docker
systemctl enable docker

# CloudWatch agent config, then start the agent with it
cp config/cloudwatch-agent.json /opt/aws/amazon-cloudwatch-agent/etc/cloudwatch-agent.json
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/etc/cloudwatch-agent.json

# Build the images now so the service only has to start them
/usr/local/bin/docker-compose build

# Setup Docker Compose service
cat > /etc/systemd/system/docker-compose-app.service <<EOL
[Unit]
Description=Docker Compose Application Service
Requires=docker.service
After=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
WorkingDirectory=/opt/application
ExecStart=/usr/local/bin/docker-compose up -d
ExecStop=/usr/local/bin/docker-compose down
TimeoutStartSec=0
Restart=on-failure
RestartSec=5s

# Security Options
NoNewPrivileges=yes
ProtectSystem=full
ProtectHome=read-only
PrivateTmp=yes

[Install]
WantedBy=multi-user.target
EOL

# Start services
systemctl daemon-reload
systemctl enable docker-compose-app
systemctl start docker-compose-app
