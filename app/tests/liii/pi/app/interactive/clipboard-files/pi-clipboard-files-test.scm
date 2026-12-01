;; pi-clipboard-files
;; 从平台文件列表生成编辑器路径文本，不读取文件内容。
;;
;; 语法
;; ----
;; (pi-clipboard-files [backend runner regular?])
;;
;; 参数
;; ----
;; backend : 平台符号；runner : 接受 argv 并返回剪贴板表示；regular? : 本地文件谓词。
;;
;; 返回值
;; ----
;; 路径之间用换行分隔；无有效引用或读取失败时返回 #f。

(import (scheme base) (liii check) (liii pi app interactive clipboard-files))
(check-set-mode! 'report-failed)

(define (sample backend command payload paths)
  (pi-clipboard-files backend
    (lambda (argv) (and (string=? command (car argv)) payload))
    (lambda (p) (member p paths))
  ) ;pi-clipboard-files
) ;define

(define urls
  "# comment\r\nfile:///tmp/A%20B.png\r\nfile://localhost/tmp/%E4%B8%AD+.txt\r\nfile:///missing\r\nfile://remote/tmp/A%20B.png\r\nfile:///bad%0Aname\r\nfile:///bad%zz"
) ;define

(define paths '("/tmp/A B.png" "/tmp/中+.txt" "/bad\nname"))
(for-each
  (lambda (entry)
    (check (sample (car entry) (cadr entry) urls paths)
      =>
      "/tmp/A B.png\n/tmp/中+.txt"
    ) ;check
  ) ;lambda
  '((macos "osascript") (wayland "wl-paste") (x11 "xclip"))
) ;for-each
(check (sample 'windows
         "powershell"
         "C:\\A B.png\r\nD:\\中.txt\r\n"
         '("C:\\A B.png" "D:\\中.txt")
       ) ;sample
  =>
  "C:\\A B.png\nD:\\中.txt"
) ;check
(check (sample 'wayland "wl-paste" "file:///missing\n" '()) => #f)
(check (sample 'macos "osascript" #f '()) => #f)

(check-report)
