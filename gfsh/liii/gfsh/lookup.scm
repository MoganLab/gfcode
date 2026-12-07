;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the Apache License, Version 2.0 (the "License");
;; you may not use this file except in compliance with the License.
;; You may obtain a copy of the License at
;;
;; http://www.apache.org/licenses/LICENSE-2.0
;;
;; Unless required by applicable law or agreed to in writing, software
;; distributed under the License is distributed on an "AS IS" BASIS,
;; WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
;; See the License for the specific language governing permissions and
;; limitations under the License.
;;

;; Windows 命令解析共享层：PATH + PATHEXT 查找逻辑同时供
;; type（查询命令类型）与 resolve（执行路径解析命令头）复用，
;; 避免两处重复实现且行为分叉。
;;
;; 关键语义：Windows 上裸名命令经 name->candidates 只生成 PATHEXT
;; 候选（.com/.exe/.bat/.cmd ...），不生成无扩展名候选。这使得当
;; shims 目录同时存在无扩展名 #!/bin/sh 脚本（如 scoop）与同名
;; .cmd 时，查找天然命中可执行的 .cmd 而跳过不能直接 CreateProcess
;; 的 sh 脚本——这是 resolve 复用本层、让执行路径解析到 scoop.cmd
;; 而非无扩展名 scoop 的根因修复点。

(define-library (liii gfsh lookup)
  (import (scheme base) (scheme char) (srfi srfi-13) (liii os) (liii string))
  (export windows-pathext-list file-executable? name->candidates
    find-direct-executable get-path-dirs join-dir-file find-dir-executables
    find-executables-in-path path-with-dir?
  ) ;export
  (begin

    (define (path-with-dir? name)
      (or (string-contains? name "/")
        (and (os-windows?)
          (or (string-contains? name "\\")
            (and (> (string-length name) 1) (char=? (string-ref name 1) #\:))
          ) ;or
        ) ;and
      ) ;or
    ) ;define

    (define (join-dir-file dir file)
      (let ((len (string-length dir)))
        (cond ((= len 0) file)
              ((memv (string-ref dir (- len 1)) '(#\/ #\\)) (string-append dir file))
              (else (string-append dir (if (os-windows?) "\\" "/") file))
        ) ;cond
      ) ;let
    ) ;define

    (define (windows-pathext-list)
      (let ((raw (getenv "PATHEXT")))
        (if (and raw (not (string-null? raw)))
          (map string-downcase (string-split raw #\;))
          '(".com" ".exe" ".bat" ".cmd")
        ) ;if
      ) ;let
    ) ;define

    (define (file-executable? p)
      (guard (e (#t #f))
        (and (not (isdir p))
          (if (os-windows?)
            (let* ((lower (string-downcase p)) (dot (string-index-right lower #\.)))
              (and (access p 'F_OK)
                dot
                (member (substring lower dot (string-length lower)) (windows-pathext-list))
                #t
              ) ;and
            ) ;let*
            (access p 'X_OK)
          ) ;if
        ) ;and
      ) ;guard
    ) ;define

    (define (name->candidates name)
      (if (not (os-windows?))
        (list name)
        (let* ((lower (string-downcase name))
               (dot (string-index-right lower #\.))
               (ext (and dot (substring lower dot (string-length lower))))
               (exts (windows-pathext-list))
              ) ;
          (if (and ext (member ext exts))
            (list name)
            (map (lambda (e) (string-append name e)) exts)
          ) ;if
        ) ;let*
      ) ;if
    ) ;define

    (define (find-direct-executable name)
      (let loop
        ((rem (name->candidates name)))
        (and (not (null? rem))
          (if (file-executable? (car rem)) (car rem) (loop (cdr rem)))
        ) ;and
      ) ;let
    ) ;define

    (define (get-path-dirs)
      (let ((p (getenv "PATH")))
        (if (or (not p) (string-null? p))
          '()
          (map (lambda (d) (if (string-null? d) "." d)) (string-split p (pathsep)))
        ) ;if
      ) ;let
    ) ;define

    (define (find-dir-executables dir candidates all?)
      (let loop
        ((rem candidates) (acc '()))
        (if (null? rem)
          (reverse acc)
          (let ((full (join-dir-file dir (car rem))))
            (if (file-executable? full)
              (if (not all?) (list full) (loop (cdr rem) (cons full acc)))
              (loop (cdr rem) acc)
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (find-executables-in-path name all?)
      (let ((cands (name->candidates name)))
        (let loop
          ((rem (get-path-dirs)) (acc '()))
          (cond ((null? rem) (reverse acc))
                (else
                  (let ((found (find-dir-executables (car rem) cands all?)))
                    (cond ((null? found) (loop (cdr rem) acc))
                          ((not all?) found)
                          (else (loop (cdr rem) (append (reverse found) acc)))
                    ) ;cond
                  ) ;let
                ) ;else
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
