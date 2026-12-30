import {
  to = aws_lambda_function.chatbot
  id = "lambdachatbotai-staging"
}

import {
  to = aws_lambda_function.recommend
  id = "lambdapromptai-staging"
}

import {
  to = aws_lambda_permission.chat_from_api
  id = "lambdachatbotai-staging/0125d152-e697-5349-b5d3-36b7dc37620c"
}

import {
  to = aws_lambda_permission.recommend_from_api
  id = "lambdapromptai-staging/f455a464-1abc-5538-946c-839f24a641fa"
}
