# (liii pi code all-in-one alarm) 模块函数分类索引

`(liii pi code all-in-one alarm)` 提供安全、失败可见的日志按行追加能力，把节点失败、切换、回溯与全链耗尽的异常记录写入按天日志 `logs/pi-YYYY-MM-DD.log`（默认为 `~/.gf/agent/logs/pi-YYYY-MM-DD.log`），时间戳使用机器本地时区，不单独维护 alarm.log。

使用时导入：

```scheme
(import (liii pi code all-in-one alarm))
```

## 查看函数文档

```bash
gf doc resolve-alarm-log-path
gf doc pi-alarm-log!
```

## 函数分类索引

- `resolve-alarm-log-path` - 解析当天日志文件的完整路径
- `pi-alarm-log!` - 向当天日志安全追加单行异常汇总记录


## 补充说明（源码注释迁移）

- 日志路径规则：未传配置目录时写用户配置目录下的 `logs/`，传入非空配置目录时写该目录下的 `logs/`。单行记录格式 `[TIMESTAMP] [TYPE] provider=P model=M error=E message="MSG"`。
- 时间戳用机器本地时区，带显式 UTC 偏移；UTC 环境输出 `Z`。
