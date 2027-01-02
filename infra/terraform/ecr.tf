import {
  to = aws_ecr_repository.rag_app
  id = "rag-app"
}

resource "aws_ecr_repository" "rag_app" {
  name                 = "rag-app"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Project = "multimodal-rag"
  }
}

import {
  to = aws_ecr_lifecycle_policy.rag_app
  id = "rag-app"
}

# Keep only the newest 3 version tags (v*). Untagged entries and the "buildcache" tag
# are left alone on purpose (they belong to tagged images or hold the CI build cache).
resource "aws_ecr_lifecycle_policy" "rag_app" {
  repository = aws_ecr_repository.rag_app.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the last 3 versions"
      selection = {
        tagStatus      = "tagged"
        tagPatternList = ["v*"]
        countType      = "imageCountMoreThan"
        countNumber    = 3
      }
      action = { type = "expire" }
    }]
  })
}