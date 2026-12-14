#!/bin/sh
# Run against the working-tree extension, with no network access required.
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
guix repl "$repo/tests/extra-profile/channel-profile.scm" "$repo" "$tmp/test" "$(command -v guix)"

extension=$(guix build -L "$repo/channel" -e '(@ (roquix packages guix-extensions) guix-import-maven)')
import_maven() (
    unset GUILE_LOAD_PATH GUILE_LOAD_COMPILED_PATH GUIX_PACKAGE_PATH GUIX_EXTENSIONS_PATH GUIX_PROFILE
    export HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/config"
    export GUIX_EXTENSIONS_PATH="$extension/share/guix/extensions/1.5"
    export GUILE_AUTO_COMPILE=0
    "$tmp/test/profile/bin/guix" import-maven --repository="$tmp/repo" "$@"
)

pom() {
    base="$tmp/repo/org/example/$1/1/$1-1"
    mkdir -p "$(dirname "$base")"
    cat >"$base.pom" <<POM
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>org.example</groupId><artifactId>$1</artifactId><version>1</version>
  <licenses><license><name>MIT</name></license></licenses>
  $2
</project>
POM
    # Only the digest is read by the importer.
    printf '%s' "$1" >"$base-sources.jar"
}

pom parent '<properties><bom.version>1</bom.version></properties>'
pom bom '<properties><lib.version>1</lib.version></properties>
  <dependencyManagement><dependencies><dependency>
    <groupId>org.example</groupId><artifactId>lib</artifactId>
    <version>${lib.version}</version>
  </dependency></dependencies></dependencyManagement>'
pom lib ''
pom compiler '<dependencies><dependency>
  <groupId>org.example</groupId><artifactId>lib</artifactId><version>2</version>
</dependency></dependencies>'
pom app '<name>${project.artifactId}</name>
  <description>Example   ${project.name}
    library</description>
  <parent><groupId>org.example</groupId><artifactId>parent</artifactId><version>1</version></parent>
  <dependencyManagement><dependencies><dependency>
    <groupId>org.example</groupId><artifactId>bom</artifactId>
    <version>${bom.version}</version><scope>import</scope><type>pom</type>
  </dependency></dependencies></dependencyManagement>
  <dependencies>
    <dependency><groupId>org.example</groupId><artifactId>compiler</artifactId>
      <version>1</version><scope>provided</scope></dependency>
    <dependency><groupId>org.example</groupId><artifactId>lib</artifactId></dependency>
    <dependency><groupId>org.example</groupId><artifactId>ignored</artifactId><scope>test</scope></dependency>
    <dependency><groupId>org.example</groupId><artifactId>ignored</artifactId><optional>true</optional></dependency>
  </dependencies>'

out="$tmp/packages.scm"
import_maven -r --module-name=org.example.app org.example:app:1 >"$out"
test "$(grep -c '#:module-name' "$out")" = 1
grep -Fq '#:module-name "org.example.app"' "$out"
grep -Fq '(description "Example app library.")' "$out"
test "$(grep '^[(]define-public' "$out" | cut -d' ' -f2)" = "java-lib
java-compiler
java-app"
grep -Fq "$(printf lib | sha256sum | cut -d' ' -f1)" "$out"
grep -Fq '(inputs (list java-compiler))' "$out"
grep -Fq '(propagated-inputs (list java-lib))' "$out"
grep -Fq 'license:expat' "$out"
guix repl -L "$repo/channel" "$out"
import_maven org.example:app:1 >"$out"
test "$(grep -c '^[(]define-public' "$out")" = 1

# The root imports a BOM but has no direct edge to lib.  The compiler's
# explicit lib:2 would fail because the mirror only contains lib:1.
pom transitive '<dependencyManagement><dependencies><dependency>
  <groupId>org.example</groupId><artifactId>bom</artifactId>
  <version>1</version><scope>import</scope><type>pom</type>
</dependency></dependencies></dependencyManagement>
<dependencies><dependency>
  <groupId>org.example</groupId><artifactId>compiler</artifactId><version>1</version>
</dependency></dependencies>'
import_maven -r org.example:transitive:1 >"$out"
grep -Fq '(propagated-inputs (list java-lib))' "$out"

# An explicit direct scope wins.  An explicit version still inherits scope.
pom scoped '<dependencyManagement><dependencies>
  <dependency><groupId>org.example</groupId><artifactId>lib</artifactId>
    <version>2</version><scope>provided</scope></dependency>
  <dependency><groupId>org.example</groupId><artifactId>ignored</artifactId>
    <version>1</version><scope>test</scope></dependency>
  <dependency><groupId>org.example</groupId><artifactId>compiler</artifactId>
    <version>1</version><scope>test</scope></dependency>
</dependencies></dependencyManagement>
<dependencies>
  <dependency><groupId>org.example</groupId><artifactId>lib</artifactId><version>1</version></dependency>
  <dependency><groupId>org.example</groupId><artifactId>ignored</artifactId></dependency>
  <dependency><groupId>org.example</groupId><artifactId>compiler</artifactId><scope>compile</scope></dependency>
</dependencies>'
import_maven -r org.example:scoped:1 >"$out"
test "$(grep -Fc '(inputs (list java-lib))' "$out")" = 2
if grep -q 'java-ignored' "$out"; then exit 1; fi
grep -Fq '(propagated-inputs (list java-compiler))' "$out"

# Exercise the release-list options with an optional and a regular dependency.
pom toolkit '<dependencies>
  <dependency><groupId>org.example</groupId><artifactId>lib</artifactId>
    <version>1</version><optional>true</optional></dependency>
  <dependency><groupId>org.example</groupId><artifactId>compiler</artifactId>
    <version>1</version></dependency>
</dependencies>'
cat >"$tmp/options.scm" <<'SCM'
(use-modules (guix import maven))
(define (generate provided)
  (car (maven->guix-packages "org.example:toolkit:1"
                             #:repository (cadr (command-line))
                             #:name 'java-example-toolkit
                             #:provided provided)))
(define package-form
  (generate '("org.example:lib" "org.example:compiler")))
(unless (and (eq? 'java-example-toolkit (cadr package-form))
             (member '(inputs (list java-lib java-compiler)) (caddr package-form))
             (not (assq 'propagated-inputs (cdr (caddr package-form))))
             (member '(propagated-inputs (list java-compiler))
                     (caddr (generate '("another.group:compiler")))))
  (error "unexpected package definition" package-form))
SCM
guix repl -L "$repo/channel" "$tmp/options.scm" "$tmp/repo"

reject() {
    if import_maven -r "$1" >"$out" 2>"$tmp/error"; then
        echo "unexpected success for $1" >&2
        exit 1
    fi
    test ! -s "$out"
    grep -Fq "$2" "$tmp/error"
}
reject org.example:../app:1 'fixed Maven release'
reject org.example:missing:1 'cannot read'
pom lib '<dependencies><dependency>
  <groupId>org.example</groupId><artifactId>app</artifactId><version>1</version>
</dependency></dependencies>'
reject org.example:app:1 'cyclic Maven dependency'
