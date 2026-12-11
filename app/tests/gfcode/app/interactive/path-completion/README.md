# (gfcode app interactive path-completion)

- `path-completion-items` — 按输入前缀列出父目录的直接子项，目录优先，保留用户输入的路径前缀。不递归、不排除隐藏项，也不读取 `.gitignore`。目录读取失败时返回空列表。
