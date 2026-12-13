#!/bin/bash
# =============================================================================
# RuoYi 4.8.1 后台 SSTI 靶机启动脚本
#   1. 把平台下发的动态 flag 落到 /flag，并销毁环境变量
#   2. 拉起 MariaDB（镜像构建期已完成初始化，冷启动只需数秒）
#   3. 启动 RuoYi 4.8.1
# =============================================================================
set -euo pipefail

# ---------------------------- 1. 动态 flag -----------------------------------
GZCTF_FLAG="${GZCTF_FLAG:-flag{local_debug_flag}}"
printf '%s' "${GZCTF_FLAG}" > /flag
chmod 400 /flag
unset GZCTF_FLAG

# ------------------------- 2. 验证码开关（可选） ------------------------------
# 默认关闭：headless 环境缺少字体时 kaptcha 会 500，导致登录不可用。
# 想完全保持官方默认（开启验证码）时，用 -e CAPTCHA_ENABLED=true 启动。
CAPTCHA_ENABLED="${CAPTCHA_ENABLED:-false}"
sed -i "s/^\( *\)captchaEnabled: .*/\1captchaEnabled: ${CAPTCHA_ENABLED}/" /opt/ruoyi/config/application.yml

# ---------------------------- 3. MariaDB -------------------------------------
mkdir -p /run/mysqld /var/lib/mysql
chown -R mysql:mysql /run/mysqld /var/lib/mysql

# 只有在数据目录为空（例如平台挂载了空卷）时才重新初始化
if [ ! -d /var/lib/mysql/mysql ]; then
    mariadb-install-db --user=mysql --datadir=/var/lib/mysql \
        --auth-root-authentication-method=normal --skip-test-db > /dev/null
fi

mysqld_safe --user=mysql --socket=/run/mysqld/mysqld.sock \
    --bind-address=127.0.0.1 > /tmp/mysqld.log 2>&1 &

for _ in $(seq 1 90); do
    if mysqladmin --socket=/run/mysqld/mysqld.sock ping > /dev/null 2>&1; then
        break
    fi
    sleep 1
done
mysqladmin --socket=/run/mysqld/mysqld.sock ping > /dev/null

# 兜底：数据库表结构不存在时重新导入（正常情况构建期已导入，跳过）
if ! mysql --socket=/run/mysqld/mysqld.sock -e "USE ry; SELECT 1 FROM sys_user LIMIT 1;" > /dev/null 2>&1; then
    mysql --socket=/run/mysqld/mysqld.sock -e "
        CREATE DATABASE IF NOT EXISTS ry DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
        CREATE USER IF NOT EXISTS 'ruoyi'@'127.0.0.1' IDENTIFIED BY 'ruoyi@RuoYi481';
        GRANT ALL PRIVILEGES ON ry.* TO 'ruoyi'@'127.0.0.1';
        FLUSH PRIVILEGES;"
    mysql --socket=/run/mysqld/mysqld.sock ry < /opt/ruoyi/sql/ry_20250416.sql
    mysql --socket=/run/mysqld/mysqld.sock ry < /opt/ruoyi/sql/quartz.sql
fi

# ---------------------------- 4. RuoYi ---------------------------------------
mkdir -p /home/ruoyi/uploadPath /home/ruoyi/logs
cd /opt/ruoyi

echo "[*] starting RuoYi 4.8.1 on :80 ..."
exec java ${JAVA_OPTS} -jar /opt/ruoyi/app.jar
