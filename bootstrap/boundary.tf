data "aws_iam_policy_document" "boundary" {
  statement {
    sid       = "DynamoDBReviews"
    actions   = ["dynamodb:PutItem", "dynamodb:Query"]
    resources = ["arn:aws:dynamodb:us-east-1:774200943820:table/reviewguard-*"]
  }
  statement {
    sid       = "Logs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["arn:aws:logs:us-east-1:774200943820:log-group:/aws/lambda/reviewguard-*:*"]
  }
  statement {
    sid     = "BedrockInvoke"
    actions = ["bedrock:InvokeModel"]
    resources = [
      "arn:aws:bedrock:*::foundation-model/*",
      "arn:aws:bedrock:us-east-1:774200943820:inference-profile/*",
    ]
  }
  statement {
    sid       = "BedrockGuardrail"
    actions   = ["bedrock:ApplyGuardrail"]
    resources = ["arn:aws:bedrock:us-east-1:774200943820:guardrail/*"]
  }
  statement {
    sid       = "SnsPublish"
    actions   = ["sns:Publish"]
    resources = ["arn:aws:sns:us-east-1:774200943820:reviewguard-*"]
  }
}

resource "aws_iam_policy" "boundary" {
  name   = "reviewguard-boundary"
  policy = data.aws_iam_policy_document.boundary.json
}