# (gfcode app interactive footer-model) 模块函数分类索引

`(gfcode app interactive footer-model)` 负责页脚右下角模型标签的纯函数组装：
普通供应商显示 `(provider) model • level`；all-in-one 伪模型精简为
`all-in-one/<chain-id>`，并把当前实际节点追加为 `-> (provider) model • level`。

```scheme
(import (gfcode app interactive footer-model))
```

## 函数分类索引

- `pi-footer-model-label` - 组装单个模型标签串
- `pi-footer-model-part` - 组装右侧完整模型串（含 all-in-one 精简与节点后缀）

## 补充说明（源码注释迁移）

- 组装 footer 右下角的模型显示串（对齐上游 pi）：
- 模型支持 reasoning 时，off 也显式显示 " • thinking off"；
- 不支持 reasoning 的模型只显示 model-id
- 右侧模型串：all-in-one 精简为 all-in-one/<chain-id>（不显示伪模型括号与
- 自身等级），普通供应商保持 (provider) model • level；有实际节点时追加
- " -\> (provider) model • level"，等级为收敛后的最终生效值。
- 右侧模型串（含 all-in-one 实际节点展示）。
- 当前节点串：(provider) model • level；第五项为实际上报的
- supports-thinking?，缺省按支持处理以兼容旧三元组/四元组载荷
