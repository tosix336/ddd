# RuoYi 4.8.1 后台 SSTI（GZ::CTF 动态容器题）

一台跑着 RuoYi 4.8.1 的企业后台，管理员账号已给出。选手需要利用
`/monitor/cache/getNames` 的 Thymeleaf 视图名注入（SSTI）拿到 `/flag`。

- **分类 / 难度**：Web / 中等偏难
- **题目类型**：动态容器（Dynamic Container）
- **Flag 模板**：`flag{[TEAM_HASH]}`
- **容器端口**：`80`
- **登录账号**：`admin / admin123`
- **flag 路径**：`/flag`
- **建议资源**：内存 1024 MB / CPU 1 核 / 存储 512 MB（JVM 512M + MariaDB ≈ 700 MB）

题解见 `writeup.md`，一键 EXP 见 `exp.py`。

---

## 1. 目录结构

```
RuoYi481-SSTI/
├── README.md                  # 本文（部署手册）
├── writeup.md                 # 题解
├── exp.py                     # 一键利用（登录 → SSTI → 读 /flag）
├── challenge.yml              # 题目元信息（参考，可在后台照着手填）
└── src/                       # 靶机构建目录（docker build 的上下文）
    ├── Dockerfile             # 两阶段：编译官方源码 + 运行环境
    ├── docker-entrypoint.sh   # 注入 flag、拉起 MariaDB、启动 RuoYi
    ├── docker-compose.yml     # 本地自测用
    ├── settings.xml           # Maven 阿里云镜像
    ├── RuoYi-v4.8.1.zip       # gitee 官方 release v4.8.1 源码包（原封不动）
    │                          # sha256: b13e4c38ec0c9ab50ed900922169b6c6b614ceb0491f729645857936a8442469
    ├── config/                # 外置配置（覆盖 jar 内默认值，jar 本身零改动）
    │   ├── application.yml
    │   └── application-druid.yml
    └── sql/
        ├── ry_20250416.sql    # 官方业务表 + 初始数据（admin/admin123）
        └── quartz.sql         # 官方定时任务表
```

## 2. 环境一致性说明

* 应用本体是 **gitee 官方 `v4.8.1` release 源码原样编译**（`mvn package`，未打补丁、
  未改一行 Java/HTML），依赖版本与官方一致：Spring Boot 2.5.15、**Thymeleaf 3.0.15**、
  Shiro 1.13.0、mysql-connector-j 8.0.33。
* 数据库用 **MariaDB 10.6**（本地实例），因为 RuoYi 4.8.1 已不依赖 Redis（走 Shiro
  EhCache）。SQL 用的是官方 `ry_20250416.sql`，初始账号仍是 `admin / admin123`。
* 所有部署相关的改动都放在 `config/` 外置配置里（Spring Boot 会优先读
  `./config/`），只改了三类东西：
  1. 数据源地址/账号（指向容器内 127.0.0.1:3306，`useSSL=false`）；
  2. `ruoyi.profile` 上传目录、devtools 热部署（关）；
  3. **`shiro.user.captchaEnabled`：默认 `false`**。
* 验证码为什么关掉：该容器是 headless 环境，kaptcha 生成图片会失败
  （实测 `SysCaptchaController: image == null` → 登录页验证码永远是空的，题目直接
  不可解）。想恢复官方默认，启动时加 `-e CAPTCHA_ENABLED=true`，但需要自己解决
  字体/图形环境问题。**除这一项外，题目环境与官方 4.8.1 完全一致。**

## 3. 构建镜像

```bash
cd src
docker build -t ruoyi481-ssti:4.8.1 .
# 构建约 3~6 分钟（要拉 maven 依赖）；镜像约 1.1 GB
```

构建期会做两件事，都是为了压低**容器冷启动时间**（GZ::CTF 有启动超时）：

1. `mvn package` 编译出 `ruoyi-admin.jar`；
2. 预初始化 MariaDB 数据目录并导入 `ry_20250416.sql` / `quartz.sql`。

实测冷启动（从 `docker run` 到 `/login` 可访问）**约 16 秒**。

## 4. 推送到镜像仓库

GZ::CTF 只会 `docker pull`，所以镜像必须在选手节点能拉到的仓库里：

```bash
# 示例：阿里云 ACR
docker tag ruoyi481-ssti:4.8.1 registry.cn-hangzhou.aliyuncs.com/<namespace>/ruoyi481-ssti:4.8.1
docker push registry.cn-hangzhou.aliyuncs.com/<namespace>/ruoyi481-ssti:4.8.1
```

如果 GZ::CTF 和出题机在同一台机器，直接用本地镜像名 `ruoyi481-ssti:4.8.1` 也可以。

## 5. 在 GZ::CTF 后台配置

「题目」→「新建题目」，按下表填：

| 配置项 | 值 |
|---|---|
| 标题 | `RuoYi 4.8.1 后台 SSTI` |
| 分类 | `Web`（没有就新建） |
| 题目类型 | **动态容器** |
| 容器镜像 | `registry.cn-hangzhou.aliyuncs.com/<namespace>/ruoyi481-ssti:4.8.1` |
| 内存限制 | `1024` MB |
| CPU 限制 | `1` |
| 存储限制 | `512` MB |
| 暴露端口 | `80` |
| 连接检查 | `http://127.0.0.1/login`（也可留空） |
| Flag 模板 | `flag{[TEAM_HASH]}` |
| 动态 Flag | **勾选** |
| 附件 | 无 |

题目描述可以直接用：

```
若依（RuoYi）4.8.1 企业级后台管理系统。

管理员账号：admin / admin123
拿到 /flag 即为通过。

提示：缓存监控里的"缓存列表"是用 Thymeleaf 片段渲染的。
```

保存后先用「创建测试容器」验证一次：容器状态运行中、`/login` 能打开、
`exp.py` 能读到平台分配的 flag，再开放给选手。

## 6. 动态 flag 是怎么注入的

GZ::CTF 启动容器时把本题（本队）的 flag 放进环境变量 `GZCTF_FLAG`。
`docker-entrypoint.sh` 里：

```bash
printf '%s' "${GZCTF_FLAG:-flag{local_debug_flag}}" > /flag   # 不加换行，保证与平台完全一致
chmod 400 /flag
unset GZCTF_FLAG                                             # 销毁环境变量，防止 /proc/self/environ 偷看
```

之后才启动 MariaDB 和 RuoYi。所以：

* flag 每次开容器都可能不同，一队一份；
* `/flag` 权限 `400 root`，只有 Web 进程（root）能读 —— 必须真的 RCE/SSTI 才能拿到。

## 7. 本地自测

```bash
cd src
docker compose up -d --build          # 或先 docker build 再 compose up
python3 ../exp.py http://127.0.0.1:18080
# [+] FLAG: flag{local_test_flag}
```

不用 compose 也行：

```bash
docker run -d --name ry -p 18080:80 -e GZCTF_FLAG='flag{local_test_flag}' ruoyi481-ssti:4.8.1
```

## 8. 常见问题

| 现象 | 原因 / 处理 |
|---|---|
| 容器起来了但页面 502/超时 | 先看 `docker logs`，等 `/login` 返回 200 再放行；连接检查填 `http://127.0.0.1/login` |
| 平台提示容器启动超时 | 内存给够 1024 MB；首次拉 1.1 GB 镜像本身就慢，可提前在节点 `docker pull` |
| 登录成功但 `getNames` 返回 401/302 | 会话没带上，确认 `JSESSIONID`；该接口需要 `monitor:cache:view` 权限（admin 有） |
| payload 返回 500 且 body 是 Spring 默认 JSON | 少了 `.flush()`，或者表达式本身报错（用 `writeup.md` 里的完整 payload 对照） |
| 登录页没有验证码 | 正常，本题默认关闭（见第 2 节）；`CAPTCHA_ENABLED=true` 才会开启，但会 `image == null` |
| 想改数据库密码 | 同时改 `config/application-druid.yml` 和 `docker-entrypoint.sh`/`Dockerfile` 里的 `ruoyi@RuoYi481` |

## 9. 出题人自查清单

- [x] 官方源码编译（`BUILD SUCCESS`，`ruoyi-admin.jar` 78 MB）
- [x] 容器冷启动 16s，`/login` 200
- [x] 换 `GZCTF_FLAG` 重启，接口返回的就是新 flag（动态 flag 生效）
- [x] `exp.py` 读 `/flag` 成功、`--cmd id` 拿到 `uid=0(root)`
- [x] `configured captcha=true` 会坏（已复现），故默认关闭并在题目说明里注明
