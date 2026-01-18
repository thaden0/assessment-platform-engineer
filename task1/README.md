# Task 1: CloudFormation

CloudFormation template for a Windows-based web application with IIS.

## What it creates

- VPC with 2 public subnets
- Application Load Balancer with HTTPS
- Windows Server EC2 instances running IIS
- AWS WAF with standard rule sets
- S3 bucket for logs
- Auto Scaling Group with health checks

## How to deploy

1. Go to CloudFormation in the AWS Console
2. Create stack > Upload template > select `WebServer.yaml`
3. Fill in the parameters:
   - **KeyPairName**: Your EC2 key pair
   - **DomainName**: Domain you own (for the SSL cert)
   - **RdpSourceCidr**: Your IP for RDP access (don't leave it open!)
4. Check the IAM acknowledgment box and create

The SSL certificate needs DNS validation. After you start the stack, go to ACM and add the CNAME record to your DNS provider.

## Verification

Once the stack shows CREATE_COMPLETE, check the Outputs tab for the LoadBalancerURL and visit it in your browser.

## Production notes

A few things I'd change for production:

- Move EC2s to private subnets with NAT gateway
- Use Systems Manager instead of RDP
- Add CloudWatch alarms for response times and error rates
- Set up proper log aggregation
- Consider multi-region for DR

## Cleanup

Delete the stack from CloudFormation. The S3 bucket has a retain policy so you'll need to delete that manually.
