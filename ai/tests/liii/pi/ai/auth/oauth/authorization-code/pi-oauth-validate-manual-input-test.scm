;; pi-oauth-validate-manual-input
;; 校验无图形化登录结果，不把用户输入、原始 JSON 或解析错误返回给界面。
;;
;; 语法
;; ----
;; (pi-oauth-validate-manual-input receipt code state expected-state)
;;
;; 参数
;; ----
;; receipt、code、state 为三个输入框的原值，未填写时传空字符串。
;; expected-state 为当前会话生成的非空 state，不来自用户输入。
;;
;; 返回值
;; ----
;; 成功只返回未经 URL 解码的 code；格式非法、字段冲突或 state 不匹配返回脱敏符号。
(import (scheme base)
  (liii check)
  (liii base64)
  (liii json)
  (liii pi ai auth oauth authorization-code)
) ;import
(check-set-mode! 'report-failed)

(define (encode text)
  (string-append "gf1." (base64url-encode (string->utf8 text)))
) ;define

(define (receipt code state)
  (encode
    (json->string `(("code" . ,code) ("state" . ,state)))
  ) ;encode
) ;define

(define validate pi-oauth-validate-manual-input)

(define state "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8")

(define code "demo+1/=")

(define example
  "gf1.eyJjb2RlIjoiZGVtbysxLz0iLCJzdGF0ZSI6IkFBRUNBd1FGQmdjSUNRb0xEQTBPRHhBUkVoTVVGUllYR0JrYUd4d2RIaDgifQ"
) ;define

(check (validate example "" "" state) => code)
(check (validate (receipt code state) code state state) => code)
(check (validate (encode " {\"state\":\"x\",\"code\":\"a\"} ") "" "" "x")
  =>
  "a"
) ;check
(check (validate example "other" state state) => 'mixed)
(check (validate example code "other" state) => 'mixed)
(check (validate example "" "" "other") => 'bad-state)
(check (validate "invalid" code state state) => 'bad-receipt)
(check (validate "" "" "" state) => 'bad-code)
(check (validate "" "" state state) => 'bad-code)
(check (validate "" code "" state) => 'bad-state)
(check (validate "" code "" "") => 'bad-state)
(check (validate "" code (string-append state " ") state) => 'bad-state)
(check (validate "" code (string-append " " state) state) => 'bad-state)
(check (validate "" #f state state) => 'bad-code)
(check (validate #f code state state) => 'bad-receipt)
(check (validate "" code #f state) => 'bad-state)

(for-each
  (lambda (value)
    (check (validate "" value state state) => value)
    (check (validate (receipt value state) "" "" state) => value)
  ) ;lambda
  (list code
    "!"
    "~"
    "gf1abc"
    "gf%2B+1/="
    "{part"
    "[token"
    "\"literal"
    (make-string 2048 #\a)
  ) ;list
) ;for-each
(for-each
  (lambda (value)
    (check (validate "" value state state) => 'bad-code)
    (check (validate (receipt value state) "" "" state) => 'bad-code)
  ) ;lambda
  (list ""
    " a"
    "a "
    "a b"
    "a\tb"
    "a\nb"
    (string (integer->char 127))
    "中文"
    (make-string 2049 #\a)
  ) ;list
) ;for-each
(for-each
  (lambda (value)
    (check-true (symbol? (validate "" value state state)))
    (check-true (symbol? (validate "" code value value)))
  ) ;lambda
  (list example "http://127.0.0.1:234/callback?code=a&state=x"
    "HTTPS://example.test/" "{\"code\":\"a\"}" "[1]" "\"field\""
  ) ;list
) ;for-each

(for-each
  (lambda (value) (check-true (symbol? (validate value "" "" state))))
  (list "gf1"
    "gf2.e30"
    "gf1."
    "gf1.abc!"
    "gf1._w"
    "gf1.++//"
    "gf1.a"
    (substring example 0 (- (string-length example) 1))
    (string-append example "==")
    (string-append example "\n")
  ) ;list
) ;for-each
(for-each
  (lambda (text) (check-true (symbol? (validate (encode text) "" "" "x"))))
  '("x" "null" "[]" "{}" "42" "\"x\"" "{\"code\":\"a\"}" "{\"state\":\"x\"}"
    "{\"code\":\"a\",\"state\":\"x\"" "{\"code\":\"a\",\"state\":\"x\"}{}"
    "{\"code\":\"a\",\"state\":\"x\",\"extra\":0}"
    "{\"code\":\"a\",\"state\":\"x\",\"state\":\"x\"}"
    "{\"code\":\"a\",\"code\":\"b\",\"state\":\"x\"}"
    "{\"code\":\"a\",\"state\":null}" "{\"code\":5,\"state\":\"x\"}")
) ;for-each

(check-report)
