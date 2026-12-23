#!/bin/sh
set -eu

image=${1:?Usage: sh tests/ssh.sh IMAGE}
host_key=/etc/ssh/ssh_host_rsa_key

run_bastion() {
  docker run --rm --network none --platform "${BASTION_TEST_PLATFORM:-linux/amd64}" \
    -e PERMITTED_GITHUB_USERNAMES= "$@"
}

image_has_no_host_key() {
  run_bastion --entrypoint /bin/sh "$image" -ec '
    for path in /etc/ssh/ssh_host_*; do
      if [ -e "$path" ]; then
        echo "Baked host key material: $path" >&2
        exit 1
      fi
    done
  '
}

new_containers_get_distinct_rsa_keys() {
  first=$(run_bastion "$image" ssh-keygen -lf "$host_key") || return 1
  second=$(run_bastion "$image" ssh-keygen -lf "$host_key") || return 1
  first=$(printf '%s\n' "$first" | tail -n 1)
  second=$(printf '%s\n' "$second" | tail -n 1)
  case "$first" in 4096\ *\ \(RSA\)) ;; *) return 1 ;; esac
  case "$second" in 4096\ *\ \(RSA\)) ;; *) return 1 ;; esac
  first_fingerprint=$(printf '%s\n' "$first" | cut -d ' ' -f 2)
  second_fingerprint=$(printf '%s\n' "$second" | cut -d ' ' -f 2)
  [ "$first_fingerprint" != "$second_fingerprint" ]
}

same_container_retains_its_key() {
  run_bastion "$image" /bin/sh -ec '
    first=$(ssh-keygen -lf "$1")
    /root/entrypoint.sh /usr/sbin/sshd -t
    [ "$first" = "$(ssh-keygen -lf "$1")" ]
  ' sh "$host_key"
}

sshd_loads_its_configuration() {
  run_bastion "$image" /usr/sbin/sshd -t
}

ssh_requires_rsa_4096() {
  run_bastion "$image" /bin/sh -ec '
    workdir=$(mktemp -d)
    ssh-keygen -q -t rsa -b 4096 -N "" -f "$workdir/strong"
    ssh-keygen -q -t rsa -b 1024 -N "" -f "$workdir/short"
    cat "$workdir/strong.pub" "$workdir/short.pub" > /root/.ssh/authorized_keys
    printf "bastion-test %s\n" "$(ssh-keygen -y -f "$1")" > "$workdir/known_hosts"
    /usr/sbin/sshd -o ListenAddress=127.0.0.1 -p 2222

    connect() {
      ssh -F /dev/null -fNT -p 2222 -i "$workdir/$1" \
        -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=3 \
        -o StrictHostKeyChecking=yes -o HostKeyAlias=bastion-test \
        -o "UserKnownHostsFile=$workdir/known_hosts" -o ExitOnForwardFailure=yes \
        -L "127.0.0.1:$2:127.0.0.1:2222" root@127.0.0.1
    }

    connect strong 18081
    if connect short 18082 > "$workdir/short.log" 2>&1; then
      echo "sshd accepted a 1024-bit RSA key" >&2
      exit 1
    fi
    grep -F "Permission denied (publickey)" "$workdir/short.log"
  ' sh "$host_key"
}

ssh_refuses_finite_field_dh() {
  run_bastion "$image" /bin/sh -ec '
    workdir=$(mktemp -d)
    ssh-keygen -q -t rsa -b 4096 -N "" -f "$workdir/strong"
    cat "$workdir/strong.pub" > /root/.ssh/authorized_keys
    printf "bastion-test %s\n" "$(ssh-keygen -y -f "$1")" > "$workdir/known_hosts"
    /usr/sbin/sshd -o ListenAddress=127.0.0.1 -p 2222

    connect() {
      ssh -F /dev/null -fNT -p 2222 -i "$workdir/strong" \
        -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=3 \
        -o StrictHostKeyChecking=yes -o HostKeyAlias=bastion-test \
        -o "UserKnownHostsFile=$workdir/known_hosts" -o ExitOnForwardFailure=yes \
        -o "KexAlgorithms=$1" -L "127.0.0.1:$2:127.0.0.1:2222" root@127.0.0.1
    }

    if connect diffie-hellman-group16-sha512 18083 > "$workdir/dh.log" 2>&1; then
      echo "sshd accepted finite-field Diffie-Hellman" >&2
      exit 1
    fi
    grep -F "no matching key exchange method found" "$workdir/dh.log"
    connect ecdh-sha2-nistp384 18084
  ' sh "$host_key"
}

result=0
for check in image_has_no_host_key new_containers_get_distinct_rsa_keys \
  same_container_retains_its_key sshd_loads_its_configuration ssh_requires_rsa_4096 \
  ssh_refuses_finite_field_dh
do
  if "$check"; then
    printf 'PASS %s\n' "$check"
  else
    printf 'FAIL %s\n' "$check" >&2
    result=1
  fi
done
exit "$result"
