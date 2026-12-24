# (gfcode app interactive app) 模块函数分类索引

`(gfcode app interactive app)` 实现了 Pi 交互式全屏终端应用程序的状态机与界面控制器。

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc "函数名"
```

或者指定库名：

```bash
gf doc liii/pi/code/modes/interactive/app "函数名"
```

## 函数分类索引

### 一、构造与判定

- `make-pi-app` - 构造交互式应用实例
- `pi-app?` - 判定对象是否为交互式应用实例

### 二、核心组件与状态访问

- `pi-app-term` - 获取应用关联的终端
- `pi-app-screen` - 获取应用关联的屏幕缓冲区
- `pi-app-editor` - 获取输入编辑器组件
- `pi-app-queue` - 获取任务执行队列
- `pi-app-chat` - 获取对话记录卡片列表
- `pi-app-working` - 获取工作状态指示器
- `pi-app-working-tick!` - 推进工作指示器动画节拍

### 三、渲染与输入处理

- `pi-app-render!` - 渲染完整应用界面并更新光标
- `pi-app-handle-input!` - 处理按键与快捷键输入
- `pi-app-handle-mouse!` - 处理单次鼠标事件
- `pi-app-handle-mouse-events!` - 批量合并与处理鼠标事件队列

### 四、消息提交流程

- `pi-app-submit!` - 提交用户输入消息
- `pi-app-submit-initial!` - 提交初始 prompt
- `pi-app-drain-queue!` - 排空并处理待发消息队列
- `pi-app-add-user-message!` - 追加用户消息卡片
- `pi-app-add-assistant-text!` - 追加助手流式回复文本
- `pi-app-add-tool-result!` - 追加工具调用结果卡片
- `pi-app-add-retry-message!` - 追加重试提示卡片

### 五、通道与异步事件

- `pi-app-jobs-chan` - 获取任务分发通道
- `pi-app-event-chan` - 获取异步事件通道
- `pi-app-abort-chan` - 获取中断控制通道
- `pi-app-bash-jobs-chan` - 获取 Bash 任务通道
- `pi-app-poll-events!` - 轮询并派发异步通道事件

### 六、模式与思考状态

- `pi-app-bash-mode?` - 是否处于 Bash 命令直发模式
- `pi-app-thinking-level` - 获取当前模型思考级别
- `pi-app-supports-thinking?` - 当前模型是否支持深度思考
- `pi-app-cycle-thinking!` - 循环切换思考级别
- `pi-app-toggle-thinking!` - 切换思考内容折叠状态
- `pi-app-hide-thinking?` - 思考内容是否折叠隐藏
- `pi-app-default-thinking-level` - 获取当前默认思考级别
- `pi-app-available-thinking-levels` - 获取当前支持的思考级别列表

### 七、工具与命令

- `pi-app-tools-expanded?` - 工具详细输出是否展开
- `pi-app-toggle-tool-output!` - 切换工具输出展开状态
- `pi-app-run-bash!` - 调度执行单条 Bash 命令
- `pi-app-active-selector` - 获取当前激活的交互选择器组件
- `pi-app-slash-command-menu` - 获取斜杠命令菜单组件

### 八、模型与供应商

- `pi-app-provider` - 获取当前模型的供应商名称
- `pi-app-model` - 获取当前模型信息
- `pi-app-models` - 获取已激活模型列表
- `%pi-app-job-payload` - 构造任务调用载荷

### 九、会话恢复

- `pi-app-resume-command?` - 判定是否为恢复会话命令
- `pi-app-submit-resume!` - 提交恢复会话命令
- `pi-app-handle-resume-event!` - 处理会话恢复选择事件

### 十、视口与滚动

- `pi-app-scroll-view` - 获取对话记录滚动视口组件
- `pi-app-scroll-up!` - 视口向上滚动一页
- `pi-app-scroll-down!` - 视口向下滚动一页
- `pi-app-scroll-top!` - 视口滚动至顶部
- `pi-app-scroll-bottom!` - 视口滚动至底部
- `pi-app-scroll-line-up!` - 视口向上滚动一行
- `pi-app-scroll-line-down!` - 视口向下滚动一行
- `pi-app-frame-lines` - 计算当前帧渲染行集合
- `pi-app-transcript-lines` - 导出对话完整文本行列表
- `pi-app-wheel-accelerator` - 滚轮加速度计算器

## 补充说明（源码注释迁移）

- busy 首拍：整帧渲染（布局可能变化，需完整重算），从 ⠋ 起始
- 轻量路径：busy 期间布局不变（每拍仅 spinner 帧变化），
- 基于上帧仅替换 Working 边框行，避免每拍重算整帧
- （长会话整帧重算成本可达 \~16ms，导致空闲 CPU \~20%）。
- 回退条件：选择器激活（编辑器行被替换，行定位不适用）
- 或尚无缓存帧（首次 busy 前未渲染过）
- 输入分发：命令菜单激活时处理选择键，其余输入仍交给编辑器；
- thinking 选择器优先，与既有主循环行为一致；
- Windows 使用 alt+q，其他平台使用 alt+enter 排队 follow-up；
- busy 时等运行结束，空闲时等同回车。
- 与编辑器原生提交同步：入历史 + 清空输入框
- 首次按 Up / ctrl-p（补全菜单未占用 up）时懒加载磁盘提问：
- 菜单打开时 up 仍归菜单，历史既不灌入也不被翻动
- 鼠标事件处理：滚轮上下滚动对话记录；点击派发给 doc 组件树
- （由卡片自身回调完成点击切换展开）；批量入口把连续滚轮合并为一次滚动
- 用事件自带的到达时刻而非处理时刻：合并批次内各事件的间隔
- 是滚轮加速的唯一依据，统一取处理时刻会把间隔记为 0 而抹平加速
- （Issue #1382）。无时间戳的旧事件回退到处理时刻，行为不变。
- 参数名与调用侧关键字一一对应（:terminal/:handler/:bash-handler/:record-sink 等）
- 全屏模式：备用屏整帧渲染，内容不随终端滚动
- 上下文窗口：页脚左下角上下文占比的容量分母
- 独立于 jobs-chan 的“最新请求选择”通道（latest-wins）：
- /model 与 /thinking 发布完整选择快照，Worker 请求前排空应用最后一项
- 对话记录（页眉 + 消息卡片）作为可滚动视口内容；
- 启动恢复：带 session-file 创建 app 时重建可见历史（只读）
- 无自定义 handler 时启动后台 agent worker
