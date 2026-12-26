#!/usr/bin/env bash
# chart-image.sh <chart, packaged or not> <image tag>
# The chart must name exactly the image that the workflows publish, or nobody can pull it.
set -euo pipefail

package="${1:?usage: chart-image.sh <chart, packaged or not> <image tag>}"
tag="${2:?usage: chart-image.sh <chart, packaged or not> <image tag>}"

named="$(helm template chart "${package}" | yq -N '.. | select(tag == "!!map") | .image | select(tag == "!!str")' | sort -u)"
value="$(helm show values "${package}" | yq '.image.repository // ""')"
[ -z "${named}" ] && [ -z "${value}" ] && echo "✅ ${package##*/} names no image" && exit 0

for flow in ci cd; do
  address="$(yq '.jobs.docker.with.image_repository // ""' ".github/workflows/${flow}.yaml")"
  [ -z "${address}" ] && echo "❌ ${flow}.yaml does not say where it publishes the image" >&2 && exit 1
  [ "${named}" != "${address}:${tag}" ] && echo "❌ ${package##*/} names '${named//$'\n'/, }', but ${flow}.yaml publishes '${address}:${tag}'" >&2 && exit 1
  shared="$(yq '.jobs.docker.uses // ""' ".github/workflows/${flow}.yaml")"
  handed="$(yq '.. | select(has("CI_DOCKER_REPOSITORY")) | .CI_DOCKER_REPOSITORY' "${shared}")"
  # shellcheck disable=SC2016 # the expression of GitHub, not of the shell
  [ "${handed}" != '${{ inputs.image_repository }}' ] && echo "❌ ${shared##*/} does not hand the address from ${flow}.yaml to docker.sh" >&2 && exit 1
done

echo "✅ ${package##*/} names the image that ci.yaml and cd.yaml publish: ${named}"
