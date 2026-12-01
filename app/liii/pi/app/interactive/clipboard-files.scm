;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi app interactive clipboard-files)
  (export pi-clipboard-files)
  (import (scheme base)
    (liii either)
    (liii list)
    (liii os)
    (liii path)
    (liii string)
    (liii subprocess)
    (liii uri record)
  ) ;import
  (begin
    ;; Match Pi's AppKit file-URL reader. Emit URLs, not raw paths, so a
    ;; filename containing a newline cannot become two clipboard entries.
    (define %macos-files-script
      (string-append "ObjC.import('AppKit');"
        " const files = $.NSPasteboard.generalPasteboard.readObjectsForClassesOptions("
        "$.NSArray.arrayWithObject($.NSURL.class), $({NSPasteboardURLReadingFileURLsOnlyKey: true}));"
        " const urls = []; for (let i = 0; i < files.count; i++)"
        " urls.push(ObjC.unwrap(files.objectAtIndex(i).absoluteString)); urls.join('\\n');"
      ) ;string-append
    ) ;define

    (define %windows-files-script
      (string-append "[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false);"
        " Add-Type -AssemblyName System.Windows.Forms;"
        " [System.Windows.Forms.Clipboard]::GetFileDropList() | ForEach-Object { $_ }"
      ) ;string-append
    ) ;define

    (define (%read-command argv)
      (let ((result (run-either argv :timeout 2 :stderr 'discard)))
        (and (either-right? result) (to-right result))
      ) ;let
    ) ;define

    (define (%clipboard-backend)
      (cond ((os-macos?) 'macos)
            ((os-windows?) 'windows)
            ((and (os-linux?) (getenv "WAYLAND_DISPLAY")) 'wayland)
            ((and (os-linux?) (getenv "DISPLAY")) 'x11)
            (else #f)
      ) ;cond
    ) ;define

    (define (%clipboard-command backend)
      (case backend
       ((macos) (list "osascript" "-l" "JavaScript" "-e" %macos-files-script))
       ((windows)
        (list "powershell" "-NoProfile" "-NonInteractive" "-STA" "-Command"
          %windows-files-script
        ) ;list
       ) ;
       ((wayland) '("wl-paste" "--no-newline" "--type" "text/uri-list"))
       ((x11) '("xclip" "-selection" "clipboard" "-t" "text/uri-list" "-o"))
       (else #f)
      ) ;case
    ) ;define

    (define (%local-url-path url)
      (let ((encoded (cond ((string-starts? url "file:///") (substring url 7))
                           ((string-starts? url "file://localhost/") (substring url 16))
                           (else #f)
                     ) ;cond
            ) ;encoded
           ) ;
        (and encoded
          (not
            (string-any (lambda (ch) (or (char=? ch #\?) (char=? ch #\#))) encoded)
          ) ;not
          ;; uri-decode is also used for form data, where + means space.
          (uri-decode (string-replace encoded "+" "%2B"))
        ) ;and
      ) ;let
    ) ;define

    (define (%control-char? ch)
      (let ((n (char->integer ch)))
        (or (< n 32) (<= 127 n 159))
      ) ;let
    ) ;define

    (define (%windows-absolute? p)
      (and (> (string-length p) 2)
        (let ((drive (string-ref p 0)))
          (or (char<=? #\A drive #\Z) (char<=? #\a drive #\z))
        ) ;let
        (char=? (string-ref p 1) #\:)
        (memv (string-ref p 2) '(#\\ #\/))
      ) ;and
    ) ;define

    (define (%existing-path entry windows? regular?)
      (catch #t
        (lambda ()
          (let ((p (if windows? entry (%local-url-path entry))))
            (and p
              (not (string-any %control-char? p))
              (if windows? (%windows-absolute? p) (not (string-starts? p "//")))
              (regular? p)
              p
            ) ;and
          ) ;let
        ) ;lambda
        (lambda _ #f)
      ) ;catch
    ) ;define

    (define* (pi-clipboard-files (backend (%clipboard-backend))
               (runner %read-command)
               (regular? path-file?)
             ) ;pi-clipboard-files
      (let* ((command (%clipboard-command backend))
             (out
               (and command (catch #t (lambda () (runner command)) (lambda _ #f)))
             ) ;out
            ) ;
        (and (string? out)
          (let* ((lines (string-split (string-replace out "\r\n" "\n") #\newline))
                 (paths
                   (filter string?
                     (map (lambda (line) (%existing-path line (eq? backend 'windows) regular?))
                       lines
                     ) ;map
                   ) ;filter
                 ) ;paths
                ) ;
            (and (pair? paths) (string-join paths "\n"))
          ) ;let*
        ) ;and
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
