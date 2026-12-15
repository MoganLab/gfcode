# (liii pi code config base) 模块函数索引

`(liii pi code config base)` 提供 resolve-pi-config 的 base-cfg 组装段：
把已解析的 provider/model/工具/代理等字段收敛为 `<pi-config>`，供
config.scm 主流程注入 oauth 钩子。

使用时导入：

```scheme
(import (liii pi code config base))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-make-base-config
```

## 函数分类索引

### 配置组装
- `pi-make-base-config` - 组装 base-cfg（含 tool-execution 模式、headers、gfsh）