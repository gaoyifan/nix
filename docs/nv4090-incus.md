# nv4090 用户容器

在宿主上以 Incus 管理员身份操作。所有实例使用本机 `default` 项目和
`incusbr0`。宿主管理 SSH 使用 822，用户入口使用 2222。外部用户通过校园网或
Tailscale 登录。用户无需宿主账号或 Incus 权限。仅向可信管理员授予
`incus-admin`，该组可控制整个宿主。

宿主信任 `incusbr0`，虚拟机可以访问宿主上的监听服务。宿主禁止经
`tailscale0` 双向转发。需要访问 Tailscale 网络的虚拟机可运行自己的客户端。

## 创建 Ubuntu 用户

省略 `-p` 时，Incus 自动应用 Ubuntu 用户模板 `default`。
准备一把经本人核对的普通 OpenSSH 公钥。用登录名作为实例名，小写字母开头，
只用小写字母、数字和短横线，末尾不能是短横线。不要使用 root 或系统账号。

```sh
incus launch ubuntu-lts-cloud alice -c user.ssh_key="$(cat alice.pub)"
incus exec alice -- cloud-init status --wait --long
incus exec alice -- ssh-keygen -lf /home/alice/.ssh/authorized_keys
incus exec alice -- runuser -u alice -- nvidia-smi -L
```

初始化通常需要等待软件包安装完成。排查失败时查看容器的
`/var/log/cloud-init-output.log`。系统为 Ubuntu 26.04 LTS，使用独立的 UID/GID
映射、容器内免密 sudo、共享 GPU 和嵌套支持。
`default` 和 `nixos` 两个配置文件均限制每个容器最多使用 52 GiB 内存和额外
16 GiB 交换空间。宿主的 64 GiB 交换空间由所有容器和宿主进程共享。
没有独占显存和磁盘容量保证。独立网桥端口间禁止直连。容器共享宿主内核，
只适用于可信用户。

首次登录前，在宿主运行 `ssh-keygen -lf /var/lib/incus-login/host_ed25519.pub`
核对入口指纹。客户端使用可达的宿主地址，例如在 Tailscale 中执行

```sh
ssh -p 2222 alice@nv4090.ts.gaof.net
sftp -P 2222 alice@nv4090.ts.gaof.net
```

VS Code Remote-SSH 使用 TCP 转发模式。容器无需启动 sshd。入口日志通过
`journalctl -u 'incus-login@*'` 查询。

## 换钥和停用

网关每次登录读取容器里的 `~/.ssh/authorized_keys`。替换前核对新公钥。
同步更新首次启动使用的配置，避免以后重新初始化时恢复旧钥。

```sh
ssh-keygen -lf new.pub
incus config set alice user.ssh_key="$(cat new.pub)"
incus exec alice -- runuser -u alice -- sh -c 'umask 077; cat > "$HOME/.ssh/authorized_keys.new" && mv "$HOME/.ssh/authorized_keys.new" "$HOME/.ssh/authorized_keys"' < new.pub
```

换钥不终止已有会话。需要停用整个实例时执行

```sh
incus config set alice boot.autostart=false
incus stop alice
```

## 恢复基础设施

宿主 NixOS 提供 incus-login、匹配宿主驱动的只读 NVIDIA 用户态文件和
`nixos` 配置文件。创建 NixOS 容器时显式指定 `-p nixos`。

管理员可直接用 `incus profile edit default` 维护 Ubuntu 用户模板。
以下命令仅用于在空环境中首次配置。已有实例时，修改 `default` 会影响所有使用它的容器。

```sh
incus image copy images:ubuntu/26.04/cloud local: --alias ubuntu-lts-cloud --auto-update
incus profile edit default < /etc/incus/default.yaml
```

更新宿主驱动后，应在新内核模块已加载时重启使用这些挂载的 Ubuntu 容器，
核对驱动版本。新增其他业务实例时注意，所有运行中的同名容器与账号均会进入
incus-login 的认证范围。
