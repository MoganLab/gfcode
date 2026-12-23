# (gfcode app interactive plan-save)

计划另存组件：用户在预览后把当前计划 Markdown 全文写入指定 `.md` 文件。规划态经
扩展 custom UI（工厂名 `"plan-save"`）调用，执行态回看直接挂载，两者共用本组件。

## 函数分类索引

### 组件构造

- `make-plan-save-component` - 构造纯 TUI 组件（路径输入、校验、覆盖确认、写入）
- `make-plan-save-extension-component` - 把纯组件包装为扩展组件，供规划态 custom UI
- `plan-save-extension-factory` - 构造名为 `"plan-save"` 的扩展组件工厂

## 保存规则

- 保存当前预览的完整 Markdown 全文，而非待办列表或渲染文本。
- 支持绝对路径、相对路径（按会话工作目录解析）与 `~`，要求 `.md` 后缀。
- 缺省父目录自动创建；目标文件已存在时进入覆盖确认，Enter 写入、Esc 返回编辑。
- 写入失败只提示并可重新输入；Esc 取消路径输入返回菜单。
- 仅保存一次，不记录目标路径，后续计划不自动覆盖该文件。
