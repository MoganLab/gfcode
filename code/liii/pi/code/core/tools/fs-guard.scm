;;
;; 读写守卫：把底层"失败只返回 #f / -1、不抛错"的读写原语，统一转换成
;; pi 风格的工具错误，避免 edit / write / read 在无权限时静默"成功"。
;;
;; 错误文案对齐 pi（packages/coding-agent/src/core/tools/*.ts）：
;;   Could not <verb> file: <path>. Error code: EACCES.
;; 其中 verb 由调用方传入（"edit" / "write" / "read"），raw-path 保持工具入参原样。
;;
;; 判定依据（Windows / POSIX 实测）：
;;   - path-write-text 成功返回写入字节数（精确非负整数），失败返回 -1；
;;   - access 的 'R_OK / 'W_OK 在 Windows 上能反映只读属性与 ACL/UAC 拒绝，
;;     且对不存在的路径无副作用（不会创建文件）。
;;

(define-library (liii pi code core tools fs-guard)
  (import (scheme base) (liii path) (liii os) (liii gfsh state))
  (export pi-guard-access pi-guard-read-text pi-guard-read-bytes
    pi-guard-write-text pi-guard-path
  ) ;export
  (begin

    (define (%guard-error verb raw-path)
      (error 'error
        (string-append "Could not " verb " file: " raw-path ". Error code: EACCES.")
      ) ;error
    ) ;define

    ;; 路径形态预检：Windows 上 MSYS/POSIX 风格路径（/c/... /tmp/...）
    ;; 会被底层 path-resolve 当作相对路径误解析（如 /c/Users/x → C:\c\Users\x，
    ;; /tmp/x → C:\tmp\x），既不命中真实文件，write 还会误建垃圾目录。
    ;; 在路径解析前统一拦截，复用 gfsh 的检测与文案，向 agent 返回可读错误。
    ;; 非 Windows / 非 MSYS 路径直接放行，不影响其它平台与正常路径。
    ;; verb 为工具动词（"read" / "edit" / "write"），用于文案定位。
    (define (pi-guard-path raw-path verb)
      (when (sh-msys-drive-path? raw-path)
        (error 'error (sh-msys-error-message verb raw-path))
      ) ;when
      #t
    ) ;define

    ;; 早失败预检：mode 取 'R_OK 或 'W_OK
    (define (pi-guard-access abs-path raw-path verb mode)
      (unless (access abs-path mode)
        (%guard-error verb raw-path)
      ) ;unless
      #t
    ) ;define

    ;; 文本读取：path-read-text 失败时返回 #f，这里转成工具错误
    (define (pi-guard-read-text abs-path raw-path verb)
      (let ((content (path-read-text (path abs-path))))
        (unless (string? content)
          (%guard-error verb raw-path)
        ) ;unless
        content
      ) ;let
    ) ;define

    ;; 二进制读取：path-read-bytes 失败时返回 #f，这里转成工具错误
    (define (pi-guard-read-bytes abs-path raw-path verb)
      (let ((bytes (path-read-bytes (path abs-path))))
        (unless (bytevector? bytes)
          (%guard-error verb raw-path)
        ) ;unless
        bytes
      ) ;let
    ) ;define

    ;; 写入：path-write-text 成功返回写入字节数，失败返回 -1
    (define (pi-guard-write-text abs-path raw-path verb content)
      (let ((written (path-write-text (path abs-path) content)))
        (unless (and (exact-integer? written) (>= written 0))
          (%guard-error verb raw-path)
        ) ;unless
        written
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
