# Platform Engineer Assessment

My solutions for the technical assessment.

## Structure

```
/assessment-platform-engineer
├── README.md
├── task1/            # CloudFormation - Windows web app
├── task2/            # PowerShell - EC2 management
├── task3/            # SQL - Update DisplayOrder
├── task4/            # SQL - Search optimization
└── task5/            # Python - Async CSV writer
```

## Task 1: CloudFormation

CloudFormation template that sets up a Windows/IIS web server with ALB, WAF, and S3 logging. Includes auto-recovery and HTTPS via ACM.

## Task 2: PowerShell

Script to list and scale EC2 instances from the Task 1 stack. Works with the Auto Scaling Group to change instance count.

## Task 3: SQL

Stored procedure that takes JSON input and updates DisplayOrder values. Uses return codes for error handling instead of exceptions.

## Task 4: SQL

Optimized the search procedure by switching to dynamic SQL (avoids the OR/NULL anti-pattern) and added indexes for the common query patterns.

## Task 5: Python

Async function that writes tuples to CSV files. Handles file size limits and ensures file count is a multiple of a given number.
