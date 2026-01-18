# Task 2: PowerShell EC2 Manager

Script to manage EC2 instances from the Task 1 CloudFormation stack.

## Prerequisites

- AWS CLI installed and configured
- PowerShell 5.1+ or PowerShell Core

## Usage

List all instances:

```powershell
.\Manage-EC2Instances.ps1 -Action List -StackName my-webserver-stack
```

Scale to a different number of instances:

```powershell
.\Manage-EC2Instances.ps1 -Action Scale -StackName my-webserver-stack -DesiredCapacity 3
```

You can also specify `-Region` and `-Profile` if needed.

## What it does

The List action queries EC2 for instances tagged with the stack name and displays them in a table. It also shows the current ASG settings.

The Scale action updates the Auto Scaling Group's desired capacity. If you try to scale outside the min/max bounds, it adjusts those too.
