# Media pipeline smoke fixture

`pipeline-smoke-test.mp4` is a 24.8-second synthetic 320x180 video with local
speech audio. It is 377,320 bytes and contains no personal recording.

This fixture lives under `spec/fixtures`, outside every watched media intake
root. Specs use it to exercise real `ffprobe` container verification without
copying a multi-gigabyte recording or contacting YouTube.

Run the focused check with:

```sh
bundle exec rspec spec/jobs/hydrate_media_asset_job_spec.rb
```

Do not copy this fixture into a production `pending/` directory. Use the test
database and job specs for workflow checks; production retries can enqueue
real media and resume real YouTube sessions.
