# =============================================================================
#  RuoYi 4.8.1 后台 SSTI（n-day 复现）  —— 单容器靶机
#  组件：MariaDB（本地库） + RuoYi 4.8.1（官方 v4.8.1 源码原样编译，业务代码零改动）
#  动态 flag：读取 GZCTF 注入的 $GZCTF_FLAG，写入 /flag 后销毁环境变量
# =============================================================================

# ---------------------------- 阶段 1：编译官方源码 ----------------------------
FROM maven:3.9-eclipse-temurin-8 AS builder
WORKDIR /build

# RuoYi-v4.8.1.zip 为 gitee 官方 release 包（v4.8.1），sha256 见 README
COPY RuoYi-v4.8.1.zip /build/RuoYi-v4.8.1.zip
COPY settings.xml      /build/settings.xml

# jar 是 JDK 自带命令，避免基础镜像里没有 unzip
RUN cd /build && jar xf RuoYi-v4.8.1.zip \
 && cd /build/RuoYi-v4.8.1 \
 && mvn -B -q -s /build/settings.xml -DskipTests package \
 && cp ruoyi-admin/target/ruoyi-admin.jar /build/app.jar

# ---------------------------- 阶段 2：运行环境 -------------------------------
FROM eclipse-temurin:8-jre-jammy

ENV DEBIAN_FRONTEND=noninteractive \
    TZ=Asia/Shanghai \
    LANG=C.UTF-8 \
    CAPTCHA_ENABLED=false \
    JAVA_OPTS="-Xms256m -Xmx512m -Dfile.encoding=UTF-8"

# 中科大/阿里云源加速；mariadb 提供数据库，fontconfig 供验证码渲染使用
RUN set -eux; \
    sed -i 's@//archive.ubuntu.com@//mirrors.aliyun.com@g; s@//security.ubuntu.com@//mirrors.aliyun.com@g' /etc/apt/sources.list; \
    apt-get -o Acquire::Retries=8 update; \
    apt-get -o Acquire::Retries=8 install -y --no-install-recommends --fix-missing \
        mariadb-server mariadb-client curl tzdata fontconfig fonts-dejavu-core; \
    rm -rf /var/lib/apt/lists/*; \
    ln -snf /usr/share/zoneinfo/$TZ /etc/localtime; echo $TZ > /etc/timezone

WORKDIR /opt/ruoyi
COPY --from=builder /build/app.jar /opt/ruoyi/app.jar
COPY config               /opt/ruoyi/config
COPY sql                  /opt/ruoyi/sql
COPY docker-entrypoint.sh /opt/ruoyi/docker-entrypoint.sh

RUN chmod +x /opt/ruoyi/docker-entrypoint.sh \
 && mkdir -p /home/ruoyi/uploadPath /home/ruoyi/logs

# --------------------- 构建期预初始化数据库（加快冷启动） ---------------------
RUN set -eux; \
    mkdir -p /run/mysqld; \
    chown -R mysql:mysql /run/mysqld /var/lib/mysql; \
    mariadb-install-db --user=mysql --datadir=/var/lib/mysql \
        --auth-root-authentication-method=normal --skip-test-db > /dev/null; \
    mysqld_safe --user=mysql --socket=/run/mysqld/mysqld.sock \
        --bind-address=127.0.0.1 > /tmp/mysqld-boot.log 2>&1 & \
    for i in $(seq 1 90); do \
        if mysqladmin --socket=/run/mysqld/mysqld.sock ping > /dev/null 2>&1; then break; fi; \
        sleep 1; \
    done; \
    mysqladmin --socket=/run/mysqld/mysqld.sock ping; \
    mysql --socket=/run/mysqld/mysqld.sock -e "\
        CREATE DATABASE ry DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci; \
        CREATE USER 'ruoyi'@'127.0.0.1' IDENTIFIED BY 'ruoyi@RuoYi481'; \
        GRANT ALL PRIVILEGES ON ry.* TO 'ruoyi'@'127.0.0.1'; \
        FLUSH PRIVILEGES;"; \
    mysql --socket=/run/mysqld/mysqld.sock ry < /opt/ruoyi/sql/ry_20250416.sql; \
    mysql --socket=/run/mysqld/mysqld.sock ry < /opt/ruoyi/sql/quartz.sql; \
    mysqladmin --socket=/run/mysqld/mysqld.sock shutdown; \
    rm -rf /run/mysqld/* /tmp/mysqld-boot.log

EXPOSE 80

# GZ::CTF 的「连接检查」可以直接用 http://127.0.0.1/login
HEALTHCHECK --interval=15s --timeout=3s --start-period=90s --retries=3 \
    CMD curl -fsS http://127.0.0.1/login > /dev/null || exit 1

ENTRYPOINT ["/opt/ruoyi/docker-entrypoint.sh"]
