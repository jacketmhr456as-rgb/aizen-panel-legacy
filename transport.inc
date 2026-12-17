access_log off;
proxy_http_version 1.1;
proxy_set_header Host $host;
proxy_set_header Connection "";
proxy_buffering off;
proxy_request_buffering off;
proxy_socket_keepalive on;
proxy_hide_header Server;
proxy_intercept_errors on;      # a probe to this path gets the website's own 404 page, not the core's empty 404
client_max_body_size 0;
client_body_buffer_size 256k;
proxy_read_timeout 1d;
proxy_send_timeout 1d;
