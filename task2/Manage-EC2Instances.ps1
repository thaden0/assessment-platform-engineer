<#
.SYNOPSIS
    Manages EC2 instances created by the CloudFormation template from Task 1.

.DESCRIPTION
    This script lists and scales EC2 instances in a CloudFormation stack.

.PARAMETER Action
    The action to perform: 'List', 'Scale'

.PARAMETER StackName
    The name of the CloudFormation stack to manage.

.PARAMETER DesiredCapacity
    The desired number of instances when using the 'Scale' action.

.PARAMETER Region
    The AWS region. Defaults to 'us-east-1'.

.EXAMPLE
    .\Manage-EC2Instances.ps1 -Action List -StackName my-webserver-stack
    .\Manage-EC2Instances.ps1 -Action Scale -StackName my-webserver-stack -DesiredCapacity 3
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $true)]
    [ValidateSet('List', 'Scale')]
    [string]$Action,

    [Parameter(Mandatory = $true)]
    [string]$StackName,

    [Parameter(Mandatory = $false)]
    [int]$DesiredCapacity,

    [Parameter(Mandatory = $false)]
    [string]$Region = 'us-east-1',

    [Parameter(Mandatory = $false)]
    [string]$Profile
)

function Write-Log {
    param ([string]$Message, [string]$Level = 'Info')
    $colors = @{ 'Info' = 'Cyan'; 'Success' = 'Green'; 'Warning' = 'Yellow'; 'Error' = 'Red' }
    Write-Host "[$(Get-Date -Format 'HH:mm:ss')] [$Level] $Message" -ForegroundColor $colors[$Level]
}

function Get-AWSCommand {
    param ([string]$BaseCommand)
    $cmd = $BaseCommand
    if ($Region) { $cmd += " --region $Region" }
    if ($Profile) { $cmd += " --profile $Profile" }
    return $cmd
}

function Get-StackOutputValue {
    param ([string]$OutputKey)
    $cmd = Get-AWSCommand -BaseCommand "aws cloudformation describe-stacks --stack-name $StackName --query `"Stacks[0].Outputs[?OutputKey=='$OutputKey'].OutputValue`" --output text"
    try { return (Invoke-Expression $cmd 2>&1).Trim() }
    catch { return $null }
}

function Get-EC2InstanceList {
    Write-Log "Retrieving EC2 instances for stack: $StackName"
    $query = "Reservations[].Instances[].{InstanceId:InstanceId,State:State.Name,PrivateIp:PrivateIpAddress,PublicIp:PublicIpAddress,Type:InstanceType,AZ:Placement.AvailabilityZone}"
    $cmd = Get-AWSCommand -BaseCommand "aws ec2 describe-instances --filters `"Name=tag:aws:cloudformation:stack-name,Values=$StackName`" `"Name=instance-state-name,Values=pending,running,stopping,stopped`" --query `"$query`" --output json"
    
    try {
        $instances = (Invoke-Expression $cmd 2>&1) | ConvertFrom-Json
        if ($instances.Count -eq 0) { Write-Log "No instances found" -Level Warning; return }
        
        Write-Log "Found $($instances.Count) instance(s)" -Level Success
        Write-Host "`n$('=' * 100)"
        "{0,-20} {1,-12} {2,-16} {3,-16} {4,-12} {5,-20}" -f "Instance ID", "State", "Private IP", "Public IP", "Type", "AZ" | Write-Host -ForegroundColor White
        Write-Host "$('-' * 100)"
        
        foreach ($i in $instances) {
            $color = @{ 'running' = 'Green'; 'stopped' = 'Red' }[$i.State] ?? 'Yellow'
            Write-Host ("{0,-20} " -f $i.InstanceId) -NoNewline
            Write-Host ("{0,-12} " -f $i.State) -NoNewline -ForegroundColor $color
            Write-Host ("{0,-16} {1,-16} {2,-12} {3,-20}" -f $i.PrivateIp, ($i.PublicIp ?? "N/A"), $i.Type, $i.AZ)
        }
        
        $asgName = Get-StackOutputValue -OutputKey 'AutoScalingGroupName'
        if ($asgName) {
            $asgCmd = Get-AWSCommand -BaseCommand "aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $asgName --query `"AutoScalingGroups[0].{Min:MinSize,Max:MaxSize,Desired:DesiredCapacity}`" --output json"
            $asg = (Invoke-Expression $asgCmd 2>&1) | ConvertFrom-Json
            Write-Host "`nASG: $asgName | Min: $($asg.Min) | Max: $($asg.Max) | Desired: $($asg.Desired)" -ForegroundColor Cyan
        }
    }
    catch { Write-Log "Failed to list instances: $_" -Level Error; exit 1 }
}

function Set-EC2InstanceCount {
    if (-not $DesiredCapacity) { Write-Log "DesiredCapacity required for Scale action" -Level Error; exit 1 }
    
    $asgName = Get-StackOutputValue -OutputKey 'AutoScalingGroupName'
    if (-not $asgName) { Write-Log "Could not find ASG" -Level Error; exit 1 }
    
    Write-Log "Scaling $asgName to $DesiredCapacity instance(s)"
    
    $asgCmd = Get-AWSCommand -BaseCommand "aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $asgName --query `"AutoScalingGroups[0].{Min:MinSize,Max:MaxSize,Desired:DesiredCapacity}`" --output json"
    $asg = (Invoke-Expression $asgCmd 2>&1) | ConvertFrom-Json
    
    Write-Log "Current: Min=$($asg.Min), Max=$($asg.Max), Desired=$($asg.Desired)"
    
    if ($DesiredCapacity -lt $asg.Min) {
        Write-Log "Adjusting min size to $DesiredCapacity" -Level Warning
        Invoke-Expression (Get-AWSCommand -BaseCommand "aws autoscaling update-auto-scaling-group --auto-scaling-group-name $asgName --min-size $DesiredCapacity") | Out-Null
    }
    if ($DesiredCapacity -gt $asg.Max) {
        Write-Log "Adjusting max size to $DesiredCapacity" -Level Warning
        Invoke-Expression (Get-AWSCommand -BaseCommand "aws autoscaling update-auto-scaling-group --auto-scaling-group-name $asgName --max-size $DesiredCapacity") | Out-Null
    }
    
    Invoke-Expression (Get-AWSCommand -BaseCommand "aws autoscaling set-desired-capacity --auto-scaling-group-name $asgName --desired-capacity $DesiredCapacity") | Out-Null
    Write-Log "Successfully set desired capacity to $DesiredCapacity" -Level Success
    
    Start-Sleep -Seconds 5
    Get-EC2InstanceList
}

# Main
Write-Host "`n=== EC2 Instance Manager ===" -ForegroundColor Cyan
switch ($Action) {
    'List'  { Get-EC2InstanceList }
    'Scale' { Set-EC2InstanceCount }
}
Write-Log "Operation completed" -Level Success
