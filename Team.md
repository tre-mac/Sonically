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


## Ayush Kamath

**Role:** Cloud and AI Engineer and Developer

I joined Sonically in August of 2026 and have been a part of the cloud and AI team ever since. Working closely with Tremell and Zainu to bring our vision to life. I helped setup the cloud architecture which includes the Bedrock knowledge base and model, API Gateway, Lambda function, and many more features to come.

I'm a Bachelor of Science in Information Technology student at George Mason University, concentrating in Artificial Intelligence (graduating May 2027). I hold the AWS Certified AI Practitioner and am Certified in Management Essentials from Harvard Business School. 

**Why I Joined Sonically**

When Tremell came to me with the proposition to join the team, I knew I had to be a part of it. Sonically was built to help users combat choice paralysis and find new music that fits their mood. Using AI model through AWS we attmept to do just that. We have put a lot of hours into this project and we hope you find the value in it that we do. 

**What I built for Sonically**
- **Cleaned Data Sets:** I scrapped multiple datasets together and cleaned them. Using the ReccoBeats API to find valence and energy values for those songs and finally calculated an aggregate mood value by multiplying those 2 numbers together. The knowledge base contains around 114,000 songs currently.
- **Set up Bedrock Knowledge Base:** Using the cleaned datasets I set up an S3 bucket to be used with the AWS Bedrock's Knowledge Base feature. The idea behind this is to implement RAG (Retrieval Augmented Generation) with Bedrock's availble models to recommend the right songs to our users
- **Lambda Function:** AWS Lambda provides Sonically a serverless way of getting user input through our front-end and sending that over to bedrock. The lambda function also combines the the user's taste profile that they had the option to setup through our chatbot feature. It takes all this information and tries to make accurate recommendations for the user. 
- **Set up Bedrock Model:** The bedrock model is the heart of our project. I tested multiple models and configured the right one to make concise and accurate recommendations using all the information provided to us. 

**Connect:** [Github](https://github.com/ayush-kamath02) · [LinkedIn](www.linkedin.com/in/ayushkamath02)


## Zainu Sesay

**Role:** DevOps & Software Tester

I joined Sonically on September 17, 2026, on the DevOps team, where I work closely with Ayush and Tremell.

I am pursuing a Bachelor of Information Technology with a concentration in cybersecurity at George Mason University in Fairfax, Virginia (anticipated graduation May 2028), and I currently work as an Online Grocery Pickup Associate at Walmart in Dumfries, Virginia.

**Why I Joined Sonically**

I joined Sonically out of a genuine curiosity & love for music. Tremell invited me to collaborate on a project for AI-driven music discovery. We wanted to build an AI that learns what listeners enjoy and suggests tracks tailored to their moods. For listeners, Sonically solves the frustration of finding new music by recommending songs that match their current mood and curating playlists of rising underground artists.

**What I built for Sonically**
- **Engineered the deployment pipeline** using AWS CodePipeline to deliver and host the website through Amazon S3 and Amazon CloudFront.
- **Managed and maintained workflows** using GitHub to review, test, and verify code before merging and deploying updates to the live website.
- **Served as a solutions architect** researching AWS resources best suited for integration into the project.

**Connect:** [GitHub](https://github.com/ZainuSesay) · [LinkedIn](https://www.linkedin.com/in/zainusesay)
