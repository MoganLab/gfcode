;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; /exit 交互：识别显式退出指令并请求主循环退出，与快捷键 Ctrl+D 共享
;; 统一的优雅退出生命周期（清空在途队列、退出备用屏、恢复终端状态）
(define-library (gfcode app interactive app-exit)
  (export pi-app-exit-command? pi-app-submit-exit!)
  (import (scheme base) (liii string) (liii tui) (gfcode app interactive state))
  (begin

    (define (pi-app-exit-command? text)
      (string=? text "/exit")
    ) ;define

    (define (pi-app-submit-exit! app)
      (editor-set-text! (pi-app-editor app) "")
      (%pi-app-exit-requested-set! app #t)
    ) ;define

  ) ;begin
) ;define-library
