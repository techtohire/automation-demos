# CI image for the GitLab pipeline (referenced as ansible-ci:c1
# in .gitlab-ci.yml): Ansible with the Cisco collections
# (cisco.ios / cisco.nxos over netcommon network_cli).
# paramiko is pinned to 2.12 because the IOSv router only
# offers legacy SSH key-exchange algorithms.
FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
      git openssh-client sshpass \
    && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir ansible-core==2.21.6 "paramiko==2.12.0" \
    && ansible-galaxy collection install \
      cisco.ios:==11.7.1 cisco.nxos:==14.0.0 ansible.netcommon:==8.8.0
