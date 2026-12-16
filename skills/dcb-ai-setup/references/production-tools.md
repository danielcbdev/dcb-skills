# Production command suggestions

Match every detected `deploy` value. Present these as possible `forbid_command` values only. Never execute them. Confirm applicable publishing and cloud tools with the user. Deduplicate across markers.

| Marker or confirmed tool | Suggested values |
|---|---|
| vercel | `vercel deploy`, `vercel --prod`, `vercel env` |
| netlify | `netlify deploy`, `netlify env` |
| fly | `fly deploy`, `fly secrets`, `fly ssh` |
| firebase | `firebase deploy`, `firebase use`, `firebase firestore:delete`, `firebase auth:import`, `firebase functions:delete`, `firebase hosting:disable` |
| appengine | `gcloud`, `gsutil` |
| heroku | `heroku` |
| render | `render deploys create` |
| railway | `railway up`, `railway deploy` |
| docker | `docker push` |
| compose | `docker compose push`, `docker compose up` |
| serverless | `serverless deploy`, `sls deploy` |
| terraform | `terraform apply`, `terraform destroy` |
| pulumi | `pulumi up`, `pulumi destroy` |
| kubernetes | `kubectl apply`, `kubectl delete`, `kubectl edit` |
| helm | `helm install`, `helm upgrade`, `helm uninstall` |
| codemagic | `app-store-connect publish`, `google-play publish`, confirm actual publishing tools |
| fastlane | `fastlane` |
| eas | `eas submit`, `eas update` |
| supabase | `supabase db push`, `supabase functions deploy` |
| ci-deploy | Ask which CLI runs in CI and select its row |
| Publishing by stack | `npm publish`, `pnpm publish`, `cargo publish`, `twine upload`, `gem push`, `docker push` |
| Cloud CLIs | `gcloud`, `gsutil`, `aws`, `az` |
