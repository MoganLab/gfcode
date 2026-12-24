;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 卡片正文折行：统一 user / thinking / assistant 三类消息的折行口径。
;; 背景：alt-screen 整帧渲染时按终端宽度裁剪每行（truncate-to-width），
;; 卡片正文若不折行，超出宽度的部分会被直接吞掉；折行后按显示宽度逐段输出，
;; 中文等宽字符按字符宽度逐字折行。
(define-library (gfcode app interactive views wrap)
  (export %card-content-width %card-body-lines)
  (import (scheme base)
    (liii list)
    (liii tui text-width)
    (liii pi code utils shell)
  ) ;import
  (begin

    (define (%card-content-width width left-pad right-pad)
      (max 1 (- width left-pad right-pad))
    ) ;define

    (define (%card-body-lines text width left-pad right-pad style-fn)
      (append-map style-fn
        (wrap-text (sanitize-display-text text)
          (%card-content-width width left-pad right-pad)
        ) ;wrap-text
      ) ;append-map
    ) ;define

  ) ;begin
) ;define-library
