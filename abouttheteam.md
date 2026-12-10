## Tremell McAlpine Jr.

**Role:** DevOps & CloudAI Engineer · Founder

I founded Sonically and first built it in 2024 as a static web app. As AI improved, I moved the project toward letting AI analyze a listener's mood and recommend songs based on their valence and energy values, a direction I developed with the help of Ayush Kamath.

I'm a Bachelor of Science in Information Technology student at George Mason University, concentrating in Cloud Computing (graduating May 2027). I currently work as a DevSecOps Intern, and I hold the AWS Certified Cloud Practitioner, AWS Certified AI Practitioner, and Microsoft Azure Fundamentals (AZ-900) certifications.

**Why I built Sonically**

I built Sonically out of my love for music. Spotify has millions of songs and millions of listeners, but finding the right song for your current mood can be a challenge and take up a lot of time. Sonically is built to close that gap: it connects music lovers to new songs based on how they feel right now, offering an immediate solution.

**What I built for Sonically**
- **Designed the AWS architecture** (CloudFront, S3, API Gateway, Lambda, Bedrock, DynamoDB), giving the team a serverless design where every piece runs on demand, keeping costs low for a student project
- **Designed the GitHub architecture** with a protected `main` branch, feature branches, and required pull request reviews, so only reviewed code ever reaches production
- **Built the CI/CD pipeline** with AWS CodePipeline, so every merge to `main` deploys to the live site automatically, with no manual uploads
- **Hosted the site on a private S3 bucket behind CloudFront**, so the site is served securely over HTTPS while the bucket itself stays closed to the public
- **Built the AI chatbot backend** (AWS Lambda + Amazon Bedrock), which learns each user's music taste through conversation and saves it to DynamoDB, where the song recommender uses it to personalize results
- **Connected the chatbot to the website through API Gateway**, locking it to the Sonically site with CORS, which took the chatbot live in production
- **Collaborated with Ayush on Amazon Bedrock and Zainu on DynamoDB**, splitting the backend so the AI and data layers were built in parallel

**Connect:** [GitHub](https://github.com/tre-mac) · [LinkedIn](https://linkedin.com/in/tremell-mcalpine)
