# browser-oauth tests

`pi-browser-oauth-login-test.scm` verifies authorization URL creation, listener values, injectable exchange behavior, credential saving, and listener cleanup.

`pi-browser-oauth-headless-login-test.scm` covers manual authorization without starting a listener or browser. Each attempt generates a loopback `redirect_uri` with a random port in the dynamic range (49152–65535) without binding it. Authorization and token exchange use that same URI and PKCE session. Invalid manual input does not start a new attempt.

Only interactive `/login` falls back to the manual form if starting the listener, reading its port, or initializing its pipe fails. Later callback errors, denial, cancellation, timeout and token errors do not start another login. CLI `--oauth` keeps the original browser flow.
