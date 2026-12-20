set -e
sudo -E apt update

# Install basic packages
echo "INFO: Installing basic packages..." >&2
sudo -E apt install -y \
    build-essential \
    pkg-config \
    make \
    cmake \
    texinfo \
    autoconf \
    wget \
    git \
    gnupg \
    curl \
    vim \
    htop \
    unzip \
    tar \
    tree \
    fzf \
    ripgrep \
    jq \
    parallel \

# Install network tools
echo "INFO: Installing network tools..." >&2
sudo -E apt install -y \
    ca-certificates \
    lsb-release \
    software-properties-common \
    net-tools \
    iputils-ping \
    dnsutils \
    traceroute \
    proxychains4 \
    lynx \

# Install libs for compiling various software
echo "INFO: Installing libraries for compiling software..." >&2
sudo -E apt install -y \
    libboost-all-dev \
    libcurl4-openssl-dev \
    libtest-output-perl \
    libncurses-dev \
    libreadline-dev \
    libssl-dev \
    libuv1-dev \
    libpq-dev \
    libmariadb-dev \
    libsqlite3-dev \
    libffi-dev \
    libxml2-dev \
    lua5.4 \
    liblua5.4-dev \
    yacc \

# Install Python3 and related packages
echo "INFO: Installing Python3 and related packages..." >&2
sudo -E apt install -y \
    python3 \
    python-is-python3 \
    python3-dev \
    python3-pip \
    python3-venv \
    python3-setuptools \
    python3-pylatexenc \

# Install fonts and rendering dependencies
echo "INFO: Installing fonts and rendering dependencies..." >&2
sudo -E apt install -y \
    fontconfig \
    fonts-liberation \
    fonts-noto-cjk \
    fonts-noto-color-emoji \


# Install Microsoft core fonts (uncomment if needed)
# This needs to accept EULA, so may not be suitable for automated scripts.
# sudo apt install ttf-mscorefonts-installer

sudo -E apt clean
set +e
