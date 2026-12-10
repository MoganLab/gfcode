# 本地模型文件写入

`(liii pi code config model-writer)` 只操作 `models/gfcode-go-cn/`。调用 `pi-write-model-files!` 前，调用方负责将服务端对象转换为本地模型对象数组。

预检错误不会修改文件。提交后检查 `completed` 和 `failed`，若发生 I/O 错误可用同一批输入重试。
