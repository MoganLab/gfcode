;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; `gf pi` 公共品牌色：以 Logo 的蓝、绿、红三种颜色为基础，
;; 统一交互界面与配置界面的视觉语义。各界面按需将 RGB 列表转成 ANSI，
;; 不在此模块内引入终端渲染细节。
(define-library (gfcode app brand)
  (import (scheme base))
  (export brand-blue brand-green brand-red)
  (begin

    (define brand-blue '(54 180 229))
    (define brand-green '(147 213 11))
    (define brand-red '(250 66 56))

  ) ;begin
) ;define-library
