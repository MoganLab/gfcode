# (liii pi ai auth storage) 模块函数索引

`(liii pi ai auth storage)` 提供 auth.json 的读取与原子写原语（tmp 文件 + rename + chmod 0600），供 api\_key 与 oauth 两条持久化路径共用。

使用时导入：

```scheme
(import (liii pi ai auth storage))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-auth-write-json!
```

## 函数分类索引

### 读取与路径

- `pi-auth-read-json` - 读取 auth.json 并解析为关联表
  - 文件不存在或解析异常时返回 `#f`。
- `pi-auth-dir-path` - 解析配置目录（显式传入优先，缺省 \~/.gf/agent）

### 写入与替换

- `pi-auth-replace-entry` - 替换或追加某 provider 的 auth.json 条目
  - 其他 provider 的条目原样保留，匹配的键名兼容 string/symbol。
- `pi-auth-write-json!` - 原子写 auth.json（tmp + rename + chmod 0600）
  - 目录不存在时自动递归创建；非 Windows 平台对 tmp 文件设置权限 0600（`384`）后再写入内容并执行原子 rename；rename 失败抛 `"Cannot replace auth.json"`。
  - 模块内部还有 `%auth-update!`（导出）：跨登录、刷新、撤销串行化 read/modify/replace 的目录锁（`.auth-update-lock`，`mkdir` 抢占，超时约 10s 报 `"Credential file busy"`）。

### 规范化

- `pi-auth-normalize-provider` - 规范化 provider id（非空字符串）
- `pi-auth-normalize-secret` - 规范化 secret（非空 trim 后字符串）
