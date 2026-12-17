# standard framework response headers (same shape a hosted web app sends on every reply)
add_header X-Powered-By "Next.js" always;
add_header X-Request-ID $request_id always;
add_header traceparent "00-$request_id-0123456789abcdef-01" always;
