# Commit messages

- Use the affected package or component name as the subject prefix, followed by a description of the change.
- For package updates, use the format `<package-name>: Update to <version>.`

# Channel authentication

- Before merging into `master`, check out the branch to be merged and run
  the following command. Stop if authentication fails.

  ```sh
  guix git authenticate -k origin/keyring \
    7b57670de5a7a87865f04e0a6e64f914555af1ef \
    "03FB E296 FA1A 3BD4 96D2  54A3 9EE1 4034 3FB4 91CD"
  ```

- Fast-forward `master` to the verified commit with `git merge --ff-only`.
  If you rebase or otherwise change the candidate history, sign the new
  commits with an authorized key and repeat the check before merging.
