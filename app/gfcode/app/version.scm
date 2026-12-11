;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; gfcode 自身版本号解析：帮助首行与 TUI 页眉共用同一实现。
;;
;; 版本描述的始终是"正在运行的那份代码"，因此以库体顶层缓存的
;; %self-source-file 为准定位代码根，而不使用 gfproject-resolve-tool-bundle
;; 的 tool_base_dir（它描述的是哪一层配置注册了 pi 工具，与代码实际加载位置
;; 无关）。任何解析失败都被捕获并按既定顺序兜底，最终兜底为 Goldfish 的
;; (version)，不联网、不写盘、不读当前工作目录。

(define-library (gfcode app version)
  (import (scheme base) (liii json) (liii path) (liii sys) (liii gfproject tools))
  (export pi-version pi-version-from-root)
  (begin

    ;; 库体顶层缓存本源码文件的绝对路径（运行期调用 library-file 返回调用方
    ;; 文件，必须在此捕获）。
    (define %self-source-file (library-file))

    ;; 向上查找的最大层数：源码仓库与安装布局下 gfproject.json 都在 5 级之内。
    (define %max-up-levels 8)

    ;; 代码根：从本库源码文件向上查找最近的、含 gfproject.json 的目录。
    ;; 源码仓库下为仓库根；正式安装布局下为
    ;; ~/.gf/site-lisp/<organization>/<name>/<version>（其中直接含 gfproject.json）。
    (define (%code-root)
      (and %self-source-file
        (catch #t
          (lambda ()
            (let loop
              ((p (path-parent (path %self-source-file))) (n 0))
              (cond ((> n %max-up-levels) #f)
                    ((path-file? (path-join p "gfproject.json")) (path->string p))
                    (else (loop (path-parent p) (+ n 1)))
              ) ;cond
            ) ;let
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define

    ;; 读取 root 下 gfproject.json 的 package.version；缺文件、坏 JSON、缺 package
    ;; 段、版本非字符串等任何失败都返回 #f，不抛异常。
    (define (pi-version-from-root root)
      (and (string? root)
        (catch #t
          (lambda ()
            (let* ((file (path-join (path root) "gfproject.json"))
                   (pkg (json-ref (string->json (path-read-text file)) "package"))
                  ) ;
              (and (json-object? pkg) (json-ref-string pkg "version" #f))
            ) ;let*
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define

    ;; 工具注册层目录（项目层 > 用户层 > 内置层），仅作次级兜底。
    (define (%tool-base-dir)
      (catch #t
        (lambda ()
          (let ((bundle (gfproject-resolve-tool-bundle "pi")))
            (and bundle (bundle-ref bundle "tool_base_dir"))
          ) ;let
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    ;; gfcode 版本号：实际加载的代码根优先，其次工具注册目录，
    ;; 最终兜底为 Goldfish 的 (version)。
    (define (pi-version)
      (or (pi-version-from-root (%code-root))
        (pi-version-from-root (%tool-base-dir))
        (version)
      ) ;or
    ) ;define

  ) ;begin
) ;define-library
