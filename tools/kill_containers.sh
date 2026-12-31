#!/usr/bin/env bash
ids=$(docker ps -q)
if [ -n "$ids" ]; then
  docker kill $ids
else
  echo "no running containers"
fi
