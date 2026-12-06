## 2026-12-06

- Generate SSH host keys in each container so images contain no shared private key. Require RSA SHA-2 host signatures and restrict authentication and key exchange.
- Document startup, GitHub key loading, and host verification for local containers and ECS tasks. Show multiple GitHub usernames in the examples and use the public ECS service module path.
- Cite public guidance for excluding P-256 from SSH authentication and key exchange.
- Require RSA keys of at least 4096 bits to enforce the documented minimum.
