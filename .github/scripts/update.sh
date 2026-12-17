#!/bin/bash
set -euo pipefail
shopt -s nullglob
IFS=$'\n\t'

# Fetches StaticPHP release info from repository.
staticphp_release="$(
  curl --fail --silent --show-error --location \
    -H "Authorization: Bearer ${GH_TOKEN:-${GITHUB_TOKEN}}" \
    'https://api.github.com/repos/crazywhalecc/static-php-cli/releases' \
  | jq \
    --arg prefix "3." \
    '[.[] | select(.tag_name | startswith($prefix)) | select(.prerelease == false and .draft == false)] | first // empty'
)"
if [[ -z "${staticphp_release}" ]]; then
  exit 1
fi

# Parses latest StaticPHP tag from release info.
staticphp_release_tag="$(jq --raw-output '.tag_name' <<< "${staticphp_release}")"
[[ "${staticphp_release_tag}" =~ ^([0-9]+\.[0-9]+\.[0-9]+)$ ]]
TEMPLATE_STATICPHP_VERSION="${BASH_REMATCH[1]}"

# Parses latest StaticPHP release date from release info.
staticphp_release_date="$(jq --raw-output '.published_at' <<< "${staticphp_release}")"
[[ "${staticphp_release_date}" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2}) ]]
TEMPLATE_RELEASE_DATE="${BASH_REMATCH[1]}"


# Works through templates, updates definitions.
for template in .github/scripts/templates/*.yaml; do

  # Maps definition.
  definition="$(basename "${template}" '.yaml')"

  # Parses version constraints.
  [[ "${definition}" =~ ^([0-9]+)-php([0-9]+\.[0-9]+)(-dev)?$ ]]
  frankenphp_version_major="${BASH_REMATCH[1]}"
  php_version_major_minor="${BASH_REMATCH[2]}"
  dev="${BASH_REMATCH[3]}"


  # Fetches FrankenPHP release info from repository.
  frankenphp_release="$(
    curl --fail --silent --show-error --location \
      -H "Authorization: Bearer ${GH_TOKEN:-${GITHUB_TOKEN}}" \
      'https://api.github.com/repos/php/frankenphp/releases' \
    | jq \
      --arg prefix "v${frankenphp_version_major}." \
      '[.[] | select(.tag_name | startswith($prefix)) | select(.prerelease == false and .draft == false)] | first // empty'
  )"
  if [[ -z "${frankenphp_release}" ]]; then
    continue
  fi

  # Parses latest FrankenPHP tag from release info.
  frankenphp_release_tag="$(jq --raw-output '.tag_name' <<< "${frankenphp_release}")"
  [[ "${frankenphp_release_tag}" =~ ^v((([0-9]+)\.[0-9]+)\.[0-9]+)$ ]]
  TEMPLATE_FRANKENPHP_VERSION="${BASH_REMATCH[1]}"
  TEMPLATE_FRANKENPHP_VERSION_MAJOR_MINOR="${BASH_REMATCH[2]}"
  TEMPLATE_FRANKENPHP_VERSION_MAJOR="${BASH_REMATCH[3]}"

  # Parses latest FrankenPHP release date from release info.
  frankenphp_release_date="$(jq --raw-output '.published_at' <<< "${frankenphp_release}")"
  [[ "${frankenphp_release_date}" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2}) ]]
  if [[ "${BASH_REMATCH[1]}" > "${TEMPLATE_RELEASE_DATE}" ]]; then
    TEMPLATE_RELEASE_DATE="${BASH_REMATCH[1]}"
  fi


  # Fetches PHP release info from repository.
  php_release="$(
    curl --fail --silent --show-error --location \
      "https://www.php.net/releases/?json=1&version=${php_version_major_minor}&timestamp=$(date +%s)"
  )"
  if [[ -z "${php_release}" ]]; then
    continue
  fi
  if [[ -n "$(jq --raw-output '.error // empty' <<< "${php_release}")" ]]; then
    continue
  fi

  # Parses latest PHP version from release info.
  TEMPLATE_PHP_VERSION="$(jq --raw-output '.version' <<< "${php_release}")"
  TEMPLATE_PHP_VERSION_MAJOR_MINOR="${php_version_major_minor}"

  # Parses latest PHP release date from release info.
  if [[ "$(uname -s)" == 'Darwin' ]]; then
    php_release_date="$(LC_ALL=C date -j -f '%d %b %Y' "$(jq --raw-output '.date' <<< "${php_release}")" +%Y-%m-%d)"
  else
    php_release_date="$(LC_ALL=C date -d "$(jq --raw-output '.date' <<< "${php_release}")" +%Y-%m-%d)"
  fi
  if [[ "${php_release_date}" > "${TEMPLATE_RELEASE_DATE}" ]]; then
    TEMPLATE_RELEASE_DATE="${php_release_date}"
  fi


  # Fetches Composer release info from repository.
  if [[ -n "${dev}" ]]; then
    composer_release="$(
      curl --fail --silent --show-error --location \
        -H "Authorization: Bearer ${GH_TOKEN:-${GITHUB_TOKEN}}" \
        'https://api.github.com/repos/composer/composer/releases' \
      | jq \
        --arg prefix "2." \
        '[.[] | select(.tag_name | startswith($prefix)) | select(.prerelease == false and .draft == false)] | first // empty'
    )"
    if [[ -z "${composer_release}" ]]; then
      continue
    fi

    # Parses latest Composer tag from release info.
    composer_release_tag="$(jq --raw-output '.tag_name' <<< "${composer_release}")"
    [[ "${composer_release_tag}" =~ ^([0-9]+\.[0-9]+\.[0-9]+)$ ]]
    TEMPLATE_COMPOSER_VERSION="${BASH_REMATCH[1]}"

    # Parses latest Composer release date from release info.
    composer_release_date="$(jq --raw-output '.published_at' <<< "${composer_release}")"
    [[ "${composer_release_date}" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2}) ]]
    if [[ "${BASH_REMATCH[1]}" > "${TEMPLATE_RELEASE_DATE}" ]]; then
      TEMPLATE_RELEASE_DATE="${BASH_REMATCH[1]}"
    fi
  else
    TEMPLATE_COMPOSER_VERSION=""
  fi


  # Exports variables for template.
  export TEMPLATE_FRANKENPHP_VERSION
  export TEMPLATE_FRANKENPHP_VERSION_MAJOR
  export TEMPLATE_FRANKENPHP_VERSION_MAJOR_MINOR
  export TEMPLATE_PHP_VERSION
  export TEMPLATE_PHP_VERSION_MAJOR_MINOR
  export TEMPLATE_RELEASE_DATE
  export TEMPLATE_STATICPHP_VERSION
  export TEMPLATE_COMPOSER_VERSION

  # Renders template.
  # shellcheck disable=SC2016
  envsubst \
    '${TEMPLATE_FRANKENPHP_VERSION},${TEMPLATE_FRANKENPHP_VERSION_MAJOR},${TEMPLATE_FRANKENPHP_VERSION_MAJOR_MINOR},${TEMPLATE_PHP_VERSION},${TEMPLATE_PHP_VERSION_MAJOR_MINOR},${TEMPLATE_RELEASE_DATE},${TEMPLATE_STATICPHP_VERSION},${TEMPLATE_COMPOSER_VERSION}' \
    < "${template}" \
    > "image/${definition}.yaml"
done


# Checks for changes, updates
# repository, dispatches build.
if [[ "${GITHUB_REF:-}" == 'refs/heads/main' && -n "$(git status --porcelain -- 'image/*.yaml')" ]]; then

  # Commits changes.
  git add -- 'image/*.yaml'
  git commit -m 'Updates image definitions'

  # Pushes changes. Rebases, waits and
  # retries three times on conflict.
  for _ in 1 2 3; do
    if git push; then

      # Builds matrix.
      matrix="$(
        for file in $(git diff --diff-filter='d' --name-only "${GITHUB_SHA}" HEAD -- 'image/*.yaml'); do
          DEFINITION="$(basename "${file}" '.yaml')" \
            yq --output-format='json' '{
              "definition": strenv(DEFINITION),
              "version": .tags[-1],
              "tags": (.tags | join("\n"))
            }' "${file}"
        done | jq --slurp --compact-output
      )"

      # Dispatches event.
      jq \
        --argjson matrix "${matrix}" \
        --null-input \
        '{event_type: "updated", client_payload: {$matrix}}' \
      | gh api "repos/${GH_REPO}/dispatches" --input -
      break
    fi
    git pull --rebase
    sleep 3
  done
fi
