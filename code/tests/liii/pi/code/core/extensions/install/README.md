# (liii pi code core extensions install) 模块函数分类索引

`(liii pi code core extensions install)` 提供扩展单文件的安装与卸载能力，包含扩展名规范校验、目标路径解析、安装与卸载。

使用时导入：

```scheme
(import (liii pi code core extensions install))
```

## 查看函数文档

```bash
gf doc pi-valid-extension-name?
gf doc pi-resolve-install-target
gf doc pi-install-extension
gf doc pi-uninstall-extension
gf doc pi-resolve-link-source
gf doc pi-link-extension
```

## 函数分类索引

### 一、扩展安装与卸载
- `pi-valid-extension-name?` - 判断扩展名是否符合命名规范
- `pi-resolve-install-target` - 解析扩展安装的目标文件路径
- `pi-install-extension` - 安装本地 .scm 单文件扩展到扩展目录
- `pi-uninstall-extension` - 从扩展目录卸载指定的扩展

### 二、扩展本地链接
- `pi-resolve-link-source` - 解析本地待链接的扩展源码目录
- `pi-link-extension` - 将本地扩展目录软链接到扩展目录
