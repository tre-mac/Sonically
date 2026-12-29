import {
  to = aws_apigatewayv2_api.api
  id = "cenzgft1i3"
}

import {
  to = aws_apigatewayv2_integration.chat
  id = "cenzgft1i3/4brg2v8"
}

import {
  to = aws_apigatewayv2_integration.recommend
  id = "cenzgft1i3/w6tyras"
}

import {
  to = aws_apigatewayv2_route.chat
  id = "cenzgft1i3/vv70iam"
}

import {
  to = aws_apigatewayv2_route.recommend
  id = "cenzgft1i3/7h3vfss"
}

import {
  to = aws_apigatewayv2_stage.default
  id = "cenzgft1i3/$default"
}

import {
  to = aws_cloudfront_origin_access_control.site
  id = "E3ESW5PQVB2IJG"
}

import {
  to = aws_cloudfront_distribution.site
  id = "E3KFAJIYCKBH23"
}
