#!/bin/bash

SCRIPT_PATH="$( cd -- "$(dirname "$0")" >/dev/null 2>&1 ; pwd -P )"
ANSIBLE_PROJECT_PATH=$(dirname "$SCRIPT_PATH")

echo "Switching to ${ANSIBLE_PROJECT_PATH}"
cd "${ANSIBLE_PROJECT_PATH}"

if [[ -d ./venv/ ]]
then
    echo "removing old venv"
    rm -rf ./venv/
fi

if [[ -d ./galaxy/ ]]
then
    echo "removing old galaxy"
    rm -rf ./galaxy/
fi

echo "creating venv"
python3 -m venv ./venv

echo "updating pip"
./venv/bin/pip install -U pip

echo "installing wheel"
./venv/bin/pip install -U wheel

echo "installing ansible and other requirements"
./venv/bin/pip install -r requirements.txt

echo "installing ansible-galaxy requirements"
./venv/bin/ansible-galaxy install -r requirements.yml

echo "Switching to ${ANSIBLE_PROJECT_PATH}"
cd "${ANSIBLE_PROJECT_PATH}"
