#!/bin/bash
# Run once in Google Cloud Shell: lets this account's GitHub builds upload to Google Play with no stored key.
P=muntaqayat; N=581548975960; SA=play-upload@$P.iam.gserviceaccount.com
gcloud iam service-accounts create play-upload --display-name="Play upload" --project $P
gcloud iam workload-identity-pools create github --location=global --display-name=GitHub --project $P
gcloud iam workload-identity-pools providers create-oidc github --location=global --workload-identity-pool=github --project $P \
  --issuer-uri=https://token.actions.githubusercontent.com \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository_owner=assertion.repository_owner,attribute.repository=assertion.repository" \
  --attribute-condition="assertion.repository_owner=='www774475437-svg'"
M="principalSet://iam.googleapis.com/projects/$N/locations/global/workloadIdentityPools/github/attribute.repository_owner/www774475437-svg"
for R in roles/iam.workloadIdentityUser roles/iam.serviceAccountTokenCreator; do
  gcloud iam service-accounts add-iam-policy-binding $SA --role $R --member "$M" --project $P >/dev/null && echo "OK $R"
done
gcloud iam service-accounts describe $SA --project $P --format='value(email)' && echo SETUP-DONE
