{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "EcrRegistry",
      "Effect": "Allow",
      "Action": [
        "ecr:GetAuthorizationToken",
        "ecr:DescribeRegistry",
        "ecr:GetRegistryScanningConfiguration",
        "ecr:PutRegistryScanningConfiguration",
        "inspector2:Enable",
        "inspector2:Disable",
        "inspector2:BatchGetAccountStatus",
        "inspector2:ListAccountPermissions"
      ],
      "Resource": "*"
    },
    {
      "Sid": "EcrRepo",
      "Effect": "Allow",
      "Action": "ecr:*",
      "Resource": "arn:aws:ecr:${REGION}:${ACCOUNT_ID}:repository/talatwo-*"
    },
    {
      "Sid": "Eks",
      "Effect": "Allow",
      "Action": "eks:*",
      "Resource": [
        "arn:aws:eks:${REGION}:${ACCOUNT_ID}:cluster/talatwo-*",
        "arn:aws:eks:${REGION}:${ACCOUNT_ID}:nodegroup/talatwo-*/*/*",
        "arn:aws:eks:${REGION}:${ACCOUNT_ID}:addon/talatwo-*/*/*",
        "arn:aws:eks:${REGION}:${ACCOUNT_ID}:access-entry/talatwo-*/*",
        "arn:aws:eks:${REGION}:${ACCOUNT_ID}:podidentityassociation/talatwo-*/*"
      ]
    },
    {
      "Sid": "EksCreate",
      "Effect": "Allow",
      "Action": "eks:CreateCluster",
      "Resource": "*",
      "Condition": {
        "StringEquals": { "aws:RequestTag/Project": "talatwo" }
      }
    },
    {
      "Sid": "EksRead",
      "Effect": "Allow",
      "Action": [
        "eks:DescribeAddonVersions",
        "eks:DescribeClusterVersions",
        "eks:ListClusters",
        "eks:ListAccessPolicies"
      ],
      "Resource": "*"
    },
    {
      "Sid": "EksAccessPol",
      "Effect": "Allow",
      "Action": [
        "eks:AssociateAccessPolicy",
        "eks:DisassociateAccessPolicy"
      ],
      "Resource": "arn:aws:eks::aws:cluster-access-policy/*"
    },
    {
      "Sid": "IamProject",
      "Effect": "Allow",
      "Action": [
        "iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:UpdateRole",
        "iam:UpdateAssumeRolePolicy", "iam:TagRole", "iam:UntagRole", "iam:ListRoleTags",
        "iam:ListRolePolicies", "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole",
        "iam:PutRolePolicy", "iam:GetRolePolicy", "iam:DeleteRolePolicy", "iam:DetachRolePolicy",
        "iam:CreatePolicy", "iam:DeletePolicy", "iam:GetPolicy", "iam:GetPolicyVersion",
        "iam:ListPolicyVersions", "iam:CreatePolicyVersion", "iam:DeletePolicyVersion",
        "iam:TagPolicy", "iam:UntagPolicy", "iam:ListPolicyTags", "iam:ListEntitiesForPolicy"
      ],
      "Resource": [
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-dev-*",
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-staging-*",
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-prod-*",
        "arn:aws:iam::${ACCOUNT_ID}:policy/talatwo-dev-*",
        "arn:aws:iam::${ACCOUNT_ID}:policy/talatwo-staging-*",
        "arn:aws:iam::${ACCOUNT_ID}:policy/talatwo-prod-*"
      ]
    },
    {
      "Sid": "IamAttach",
      "Effect": "Allow",
      "Action": "iam:AttachRolePolicy",
      "Resource": [
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-dev-*",
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-staging-*",
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-prod-*"
      ],
      "Condition": {
        "ArnLike": {
          "iam:PolicyARN": [
            "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy",
            "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
            "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
            "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
            "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy",
            "arn:aws:iam::${ACCOUNT_ID}:policy/talatwo-dev-*",
            "arn:aws:iam::${ACCOUNT_ID}:policy/talatwo-staging-*",
            "arn:aws:iam::${ACCOUNT_ID}:policy/talatwo-prod-*"
          ]
        }
      }
    },
    {
      "Sid": "IamPass",
      "Effect": "Allow",
      "Action": "iam:PassRole",
      "Resource": [
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-dev-*",
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-staging-*",
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-prod-*"
      ],
      "Condition": {
        "StringEquals": {
          "iam:PassedToService": ["eks.amazonaws.com", "ec2.amazonaws.com", "vpc-flow-logs.amazonaws.com"]
        }
      }
    },
    {
      "Sid": "IamSlr",
      "Effect": "Allow",
      "Action": "iam:CreateServiceLinkedRole",
      "Resource": "arn:aws:iam::${ACCOUNT_ID}:role/aws-service-role/*",
      "Condition": {
        "StringEquals": {
          "iam:AWSServiceName": [
            "eks.amazonaws.com",
            "eks-nodegroup.amazonaws.com",
            "autoscaling.amazonaws.com",
            "elasticloadbalancing.amazonaws.com",
            "inspector2.amazonaws.com"
          ]
        }
      }
    },
    {
      "Sid": "IamOidc",
      "Effect": "Allow",
      "Action": [
        "iam:CreateOpenIDConnectProvider", "iam:DeleteOpenIDConnectProvider",
        "iam:GetOpenIDConnectProvider", "iam:TagOpenIDConnectProvider",
        "iam:UntagOpenIDConnectProvider", "iam:UpdateOpenIDConnectProviderThumbprint"
      ],
      "Resource": "arn:aws:iam::${ACCOUNT_ID}:oidc-provider/oidc.eks.${REGION}.amazonaws.com/id/*"
    },
    {
      "Sid": "IamSelfRead",
      "Effect": "Allow",
      "Action": ["iam:GetRole", "iam:ListRoleTags"],
      "Resource": [
        "arn:aws:iam::${ACCOUNT_ID}:role/talatwo-github-actions",
        "arn:aws:iam::${ACCOUNT_ID}:role/aws-service-role/*",
        "arn:aws:iam::${ACCOUNT_ID}:role/AWSServiceRoleFor*"
      ]
    },
    {
      "Sid": "KmsCreate",
      "Effect": "Allow",
      "Action": "kms:CreateKey",
      "Resource": "*",
      "Condition": {
        "StringEquals": { "aws:RequestTag/Project": "talatwo" }
      }
    },
    {
      "Sid": "KmsList",
      "Effect": "Allow",
      "Action": ["kms:ListAliases", "kms:ListKeys"],
      "Resource": "*"
    },
    {
      "Sid": "KmsKeys",
      "Effect": "Allow",
      "Action": [
        "kms:DescribeKey", "kms:GetKeyPolicy", "kms:PutKeyPolicy", "kms:GetKeyRotationStatus",
        "kms:EnableKeyRotation", "kms:ListResourceTags", "kms:TagResource", "kms:UntagResource",
        "kms:ScheduleKeyDeletion", "kms:CreateGrant", "kms:ListGrants", "kms:RetireGrant",
        "kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey*", "kms:UpdateKeyDescription",
        "kms:CreateAlias", "kms:DeleteAlias", "kms:UpdateAlias"
      ],
      "Resource": "arn:aws:kms:${REGION}:${ACCOUNT_ID}:key/*",
      "Condition": {
        "StringEquals": { "aws:ResourceTag/Project": "talatwo" }
      }
    },
    {
      "Sid": "KmsAliases",
      "Effect": "Allow",
      "Action": ["kms:CreateAlias", "kms:DeleteAlias", "kms:UpdateAlias"],
      "Resource": "arn:aws:kms:${REGION}:${ACCOUNT_ID}:alias/talatwo-*"
    },
    {
      "Sid": "Logs",
      "Effect": "Allow",
      "Action": "logs:*",
      "Resource": [
        "arn:aws:logs:${REGION}:${ACCOUNT_ID}:log-group:/aws/eks/talatwo-*",
        "arn:aws:logs:${REGION}:${ACCOUNT_ID}:log-group:/aws/vpc/talatwo-*"
      ]
    },
    {
      "Sid": "LogsList",
      "Effect": "Allow",
      "Action": "logs:DescribeLogGroups",
      "Resource": "*"
    },
    {
      "Sid": "Budgets",
      "Effect": "Allow",
      "Action": ["budgets:ViewBudget", "budgets:ModifyBudget", "budgets:ListTagsForResource", "budgets:TagResource", "budgets:UntagResource"],
      "Resource": "arn:aws:budgets::${ACCOUNT_ID}:budget/talatwo-*"
    },
    {
      "Sid": "TfState",
      "Effect": "Allow",
      "Action": ["s3:ListBucket", "s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      "Resource": [
        "arn:aws:s3:::talatwo-pipeline-tfstate-f9c38dd3",
        "arn:aws:s3:::talatwo-pipeline-tfstate-f9c38dd3/talatwo/*"
      ]
    },
    {
      "Sid": "TfLock",
      "Effect": "Allow",
      "Action": ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:DeleteItem", "dynamodb:DescribeTable"],
      "Resource": "arn:aws:dynamodb:${REGION}:${ACCOUNT_ID}:table/talatwo-pipeline-tflock"
    }
  ]
}
