# (gfcode app auth loopback) 模块函数索引

loopback 服务器入口，主解释器拥有 stdin，父管道关闭时须中断 accept/read。

## 补充说明（源码注释迁移）

- Both workers are long-lived. An untimed receive can run the server
- on this watchdog's own stack and never resume until the login exits.
