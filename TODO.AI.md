# TODO

- Build and test the arm64 image

## After the buildx publish run (requested by the user)

- Results: /root/.local/tmp/claude-0/s/823238856218/scratchpad/publish/results and *.log
- Test the published casjaysdev/* images, fix what is broken (generators only, per AI.md)
- Update each dockersrc README.md, including supported ENV vars and go's workflow claim
- Commit each dockersrc repo with gitcommit
- database itself: built, not yet tested with the final templates; arm64 never built
- After the publish run: regenerate functions/entrypoint.sh in the ten base repos (failed-start exit code fix), then rebuild and republish
- State at usage limit: repos regenerated from scripts 674f3e48; publish run still going; database rebuild started, not retested
- Open question to user: should Claude fix AI.md (line 490 still lists /root/env.sh)
- Publish run and database rebuild were stopped by the user: nothing published, do not restart unasked
- READMEs updated; dockersrc repos still uncommitted (untested images, pushing would let CI publish)
- Open: AI.md drift (root/env.sh, SSL_KEY/CERT defaults, HEALTH_ENABLED, symlink/copy/healthcheck); alpine testing has no upstream image; debian CI tags 10-13 vs .env tags; PUID does not remap an existing user
