# Bastion

Bastion runs OpenSSH in a container for TCP forwarding. The server refuses shell, command, and subsystem sessions. [Docker Hub image](https://hub.docker.com/r/dblworks/bastion)

## Running

Replace `IMAGE_TAG` and the example GitHub usernames with your values.

```shell
docker run --name bastion \
  -p 127.0.0.1:2222:22 \
  -e "PERMITTED_GITHUB_USERNAMES=johndoe user1 user2" \
  dblworks/bastion:IMAGE_TAG
```

Connect to port 2222 as `root` with a permitted key. Use `ssh -N -L` for local TCP forwarding.

### Client keys

At startup, Bastion loads public SSH keys from GitHub for the space-separated usernames in `PERMITTED_GITHUB_USERNAMES`. Restart the container to refresh its key list.

Bastion accepts ECDSA P-384 and P-521 keys and RSA keys of at least 4096 bits with SHA-2 signatures. It rejects Ed25519 keys.

### Host identity

A fresh container generates a 4096-bit RSA host key. Restarting the same container retains its key. Each replacement container or replica has a different identity.

### Rotating known_hosts

Obtain each new public host key through an authenticated operator channel. Verify its fingerprint before updating `known_hosts`. Keep `StrictHostKeyChecking yes`. Treat host keys baked into older public images as compromised.

### SSH algorithms

Bastion excludes P-256 from authentication and key exchange as a precaution. The December 2026 NSA advisory flags ECDSA and ECDH curves other than P-384 and P-521 for review. [NSA advisory announcement](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662430/nsa-advises-immediate-transition-to-post-quantum-cryptography-to-protect-nation/) · [RFC 8268, SSH context](https://www.rfc-editor.org/rfc/rfc8268.html#section-1)

Bastion prefers hybrid post-quantum key exchange to protect recorded sessions against future decryption. [OpenSSH post-quantum guidance](https://www.openssh.org/pq.html)

## AWS ECS

Deploy Bastion with the [DBL Terraform ECS service module](https://github.com/dbl-works/terraform/tree/v2023.12.22/ecs-deploy/service).

```terraform
module "ecs_service_bastion" {
  source = "github.com/dbl-works/terraform//ecs-deploy/service?ref=v2023.12.22"

  project                         = var.project
  environment                     = var.environment
  load_balancer_target_group_name = var.bastion_target_group_name

  app_config = {
    name           = "bastion"
    image_name     = "dblworks/bastion"
    image_tag      = var.bastion_image_tag
    container_port = 22
    commands       = []
    environment_variables = {
      PERMITTED_GITHUB_USERNAMES = "johndoe user1 user2"
    }
  }
}
```

Each replacement task has a new host key. Verify it before connecting.

## Building

```shell
docker build --platform linux/amd64 -t dblworks/bastion:local .
```

## Releasing

Use the [release script](release).

## Local checks

```shell
image_id=$(docker build --platform linux/amd64 --quiet .)
sh tests/ssh.sh "$image_id"
```

The checks run with container networking disabled. They use disposable keys and validate the image's `sshd` configuration.

## Further Reads

sshd config: [ubuntu.com](https://manpages.ubuntu.com/manpages/xenial/man5/sshd_config.5.html)
