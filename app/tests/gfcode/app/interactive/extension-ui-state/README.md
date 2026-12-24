# (gfcode app interactive extension-ui-state)

扩展 UI 状态模块封装交互回答通道与 Status/Widget 集合，消除外部代码对向量下标和
alist 结构的直接访问。

## 背景

交互应用在 `<pi-app>` 中通过 `%pi-app-extension-ui` 字段保存扩展 UI 状态。原实现
是 `(vector answers items)`：`answers` 是前台回传选择/编辑结果的通道，`items` 是
形如 `((kind . title) . value)` 的 alist。`extension-ui.scm`、`app-submit.scm`、
`app-model.scm` 和 `render.scm` 都直接读取下标 `0`/`1`，并自行重组 alist，多个测试
也依赖该结构。

这使后续拆分 Status 与 Widget、为 Widget 增加位置、接入 Review Todo 等改动缺乏
稳定的状态接口，容易扩散。

## 作用

本模块把回答通道、Status 集合与 Widget 集合收拢为单一状态对象：

- 保持前台与后台 worker 共用的回答通道不变。
- 按 `(kind . title)` 键管理 Status 与 Widget，保持插入顺序。
- 同名更新先移除旧项再追加到末尾；`#f` 等同删除，与原语义一致。
- 同标题的不同 kind 互不覆盖。
- Widget 值用 `<extension-widget>` 记录保存原始行列表与规范化位置
  （`above` / `below` / `legacy`）。位置由可选 `options` 中的 `placement` 决定，
  `aboveEditor` / `belowEditor` 分别归入上方 / 下方区域；缺省或未知值归入 `legacy`，
  保持旧式调用在底部旧区域渲染。
- 向渲染层只暴露有序值视图与分组查询接口，不公开内部 alist。

`plan-mode-preview` 不在此模块管理，仍由 `<pi-app>` 的独立快照字段保存，保持其
“只保存快照、不直接显示”的现有行为。

## 接口

- `make-extension-ui-state` 以回答通道构造空状态，`extension-ui-state-answers`
  返回该通道。
- `extension-ui-state?` 判定对象是否为状态实例。
- `extension-ui-state-ref` 按 `kind + title` 查询 Status 或 Widget，缺失返回 `#f`；
  Widget 解包为原始行列表，保持兼容。
- `extension-ui-state-set!` 写入或覆盖值，传 `#f` 删除；同名更新先移除旧项再追加
  到末尾。可选第四参数 `options`（alist）的 `placement` 字段决定 Widget 位置；
  非 Widget 请求忽略 `options`。
- `extension-ui-state-remove!` 幂等删除指定键。
- `extension-ui-state-values` 按插入顺序返回所有值（Widget 解包为行列表），
  供未迁移的调用方使用。
- `extension-widget?` / `extension-widget-lines` / `extension-widget-placement`
  查询 Widget 记录的原始内容与位置。
- `extension-ui-state-widget-ref` 按标题查询 Widget 记录本身（未解包），
  缺失返回 `#f`。
- `extension-ui-state-status-values` 按插入顺序返回 Status 字符串列表。
- `extension-ui-state-widget-values` 按位置（`above` / `below` / `legacy`）
  返回 Widget 行列表列表，供渲染层组合 dock 区域。

## 后续

本模块是 #1432 PR 1 拆分的第一步（PR 1A），仅新增状态、测试和文档，不接入应用。
PR 1B 把应用构造、事件处理、业务查询和渲染读取迁移到本接口；PR 1C 收敛跨模块测试
依赖。PR 2 在此基础上引入 Widget 位置、高度限制和宽度处理。

## 补充说明（源码注释迁移）

- 规范化 placement：aboveEditor -\> above，belowEditor -\> below，
- 其余（缺失、未知）-\> legacy，保持旧式 Widget 渲染在底部区域。
- 兼容视图：按插入顺序返回解包后的值（Status 字符串、Widget 行列表）。
