# restoring-opensearch-snapshots



## Getting started

To make it easy for you to get started with GitLab, here's a list of recommended next steps.

Already a pro? Just edit this README.md and make it your own. Want to make it easy? [Use the template at the bottom](#editing-this-readme)!

## Add your files

- [ ] [Create](https://docs.gitlab.com/ee/user/project/repository/web_editor.html#create-a-file) or [upload](https://docs.gitlab.com/ee/user/project/repository/web_editor.html#upload-a-file) files
- [ ] [Add files using the command line](https://docs.gitlab.com/ee/gitlab-basics/add-file.html#add-a-file-using-the-command-line) or push an existing Git repository with the following command:

```
cd existing_repo
git remote add origin https://github.com/bhanuprakashs/opensearch-backup-restore-automation.git
git branch -M main
git push -uf origin main
```
## Purpose

This repository s build to automate opensearch cluster creation,  take snapshot of the cluster using glue jobs and restore the snapshots when needed.
This repository includes infrastructure creation inlcuding
- AWS OpenSearch Cluster
- Glue jobs
- IAM roles
- S3 bucket 

## Test and Deploy
- Ensure you have supported Terraform version. this repository is setup with v1.7.4.
- upte provider.tf with right `region`, `bucket name` and `key`. 
- Update the VPC name in data.tf to match with your vpc name.

## Terraform Plan
- run `terraform init` (initialise the terraform with privider and backend configuration)
- run `terraform plan` (list all resources to be created, updated or deleted)

### Terrafom Apply
- run `terraform apply` review the results, when prompted type 'yes'. This will apply all the changes in infrstrcture. 
 