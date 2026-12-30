<img width="672" height="568" alt="Screenshot 2026-12-10 at 10 18 18 AM" src="https://github.com/user-attachments/assets/fd0bc049-e5a6-482d-928d-5a974dffcf76" />


# Sonically Architecture

Sonically is a serverless web app on AWS. The website is static files served through CloudFront, and two AI features run on AWS Lambda behind API Gateway: a **song recommender** that finds songs for a mood, and a **chatbot** that learns each listener's music taste. Code goes from GitHub to production through an automated pipeline.

All AWS resources run in **us-east-1 (N. Virginia)**.

---

## How it fits together

**1. Deploying the website**
`GitHub (main)` → `AWS CodePipeline` → `Amazon S3`
A merged pull request on `main` starts the pipeline, which copies the site files into S3.

**2. Loading the website**
`User` → `Amazon CloudFront` → `Amazon S3`
The browser loads the site from CloudFront, which reads the files from the private S3 bucket.

**3. Chatting with the music buddy**
`User` → `API Gateway (POST /chat)` → `Chatbot Lambda` → `Amazon Bedrock` + `DynamoDB (Profiles)`
The chatbot replies, builds the listener's taste profile, and saves it.

**4. Searching for songs by mood**
`User` → `API Gateway (POST /recommend)` → `Prompt Lambda` → `Bedrock Knowledge Base` + `Amazon Bedrock` + `DynamoDB (Profiles)`
The recommender reads the listener's profile, searches the song knowledge base, and has the AI pick the best matches.

---

## Resources and why we use them

| Resource | What it does in Sonically | Why we chose it |
|---|---|---|
| **GitHub** | Stores the frontend code, with a protected `main` branch and pull request reviews | Version control and code review; only reviewed code reaches production |
| **AWS CodePipeline** | Deploys `main` to S3 automatically after every merge (Source → Deploy) | Continuous deployment with no manual uploads |
| **Amazon S3** | Stores the website files (HTML, CSS, JavaScript) | Cheap, durable storage for a static site |
| **Amazon CloudFront** | Serves the website over HTTPS from AWS edge locations | Secure HTTPS, fast loading, and keeps the S3 bucket private |
| **Amazon API Gateway** (HTTP API) | Gives the website public URLs for the AI features (`/chat`, `/recommend`) | One secure entry point to the backend, with CORS and throttling |
| **AWS Lambda** | Runs the backend code for the chatbot and the recommender | Serverless: runs only when called, no servers to manage, near-zero cost when idle |
| **Amazon Bedrock** (Claude Haiku 4.5) | The AI model behind both features | Managed AI with no model hosting; Haiku is fast and low-cost |
| **Bedrock Knowledge Base** | The song catalog the recommender searches by mood | Lets the AI recommend real songs from our data instead of inventing them |
| **Amazon DynamoDB** | Stores each listener's taste profile (`Profiles` table) | Serverless database, pay per request, fast lookups by user ID |
| **AWS IAM** | Gives each Lambda only the permissions it needs | Least privilege: limits damage if anything goes wrong |
| **Amazon CloudWatch Logs** | Records Lambda activity and errors | Troubleshooting without storing users' private messages |

---

## Resource details

### GitHub
- `main` is protected by a ruleset: changes need a pull request with 1 approval, and force pushes and branch deletion are blocked.
- Developers work on short-lived branches (`feature/`, `fix/`, `docs/`) and open a pull request into `main`.
- **Why:** `main` is what gets deployed, so every change to it is reviewed first.

### AWS CodePipeline
- Two stages: **Source** (GitHub `main`) and **Deploy** (S3, with "Extract file before deploy" on).
- No Build or Test stage: the site is plain HTML/CSS/JavaScript with nothing to compile.
- **Why:** automatic, consistent deploys, and skipping CodeBuild avoids paying for build minutes we don't need.

### Amazon S3
- Holds the deployed website files.
- **Block Public Access is on.** The bucket can't be read directly from the internet.
- **Why:** low-cost storage, and keeping it private means CloudFront is the only way in.

### Amazon CloudFront
- Serves the site over HTTPS (HTTP redirects to HTTPS), with `index.html` as the default root object.
- Reads the private bucket using **Origin Access Control (OAC)**; the bucket policy only allows this distribution.
- On the CloudFront **Free plan**.
- After each deploy, the cache is cleared with an invalidation (`/*`) so visitors get the new version.
- **Why:** secure HTTPS and fast delivery without making the bucket public.

### Amazon API Gateway (HTTP API)
- Routes: `POST /chat` → Chatbot Lambda, `POST /recommend` → Prompt Lambda.
- **CORS** only allows the Sonically CloudFront site (plus `http://localhost:8000` for local testing).
- **Throttling** limits how many requests can come in, protecting the Bedrock bill from abuse.
- **Why HTTP API instead of REST API:** cheaper and simpler, and it handles CORS preflight requests itself.

### AWS Lambda
| Function | Role | Talks to |
|---|---|---|
| **Chatbot Lambda** | Chats with the listener, builds their taste profile (genres, artists, energy, avoid, contexts), and saves it. Asks at most 10 questions. | Bedrock (Claude Haiku 4.5), DynamoDB `Profiles` (read + write) |
| **Prompt Lambda** | Takes a mood, reads the listener's profile, searches the knowledge base, and scores songs on both their numbers and the AI's judgment. Always returns 8 songs. | Bedrock Knowledge Base, Bedrock (Claude Haiku 4.5), DynamoDB `Profiles` (read only) |

- Both are Python and use only the AWS SDK built into Lambda, so each deploys as a single file.
- **Why:** pay only per request, scale automatically, and no servers to patch.

### Amazon Bedrock (Claude Haiku 4.5)
- Called through the **Converse API** using a `us.` inference profile, which keeps requests in US regions.
- The two Lambdas use the same model with **different instructions**: the chatbot follows conversation rules, and the recommender follows song-picking rules.
- **Why:** no model hosting, and Haiku is a fast, low-cost model that reliably returns structured JSON.

### Bedrock Knowledge Base
- The song catalog the recommender searches (a managed knowledge base). Each song has a **valence** (how positive it sounds, 0 to 1), an **energy** (how intense it feels, 0 to 1), and a **mood** score, which is valence × energy.
- How the Prompt Lambda picks songs:
  1. **Targets:** the AI turns the listener's request and taste profile into a target valence and energy. The target mood is valence × energy.
  2. **Search:** the Lambda retrieves 20 matching songs from the knowledge base.
  3. **Numbers score (60%):** each song is scored by how close its valence, energy, and mood are to the targets. The 15 closest go on to the next step.
  4. **AI score (40%):** the AI scores each of those 15 for what numbers can't capture: the feeling and situation in the request, genre and style, the listener's favorite artists, and whether it would be a fresh discovery.
  5. **Result:** the two scores are combined (60% numbers, 40% AI), and the top 8 songs are returned, each with a short reason.
- The AI only scores songs from the knowledge base, and songs by artists the listener said to avoid are removed.
- **Why:** recommendations come from real song data instead of the AI making songs up, the numbers keep them true to the mood, and the AI adds some judgment and variety.

### Amazon DynamoDB
| Table | Key | Holds | Written by | Read by |
|---|---|---|---|---|
| **Profiles** | `userId` | Each listener's taste profile and chatbot question count | Chatbot Lambda | Chatbot Lambda, Prompt Lambda |

- **On-demand** capacity: pay per request, nothing reserved.
- The `Profiles` table is what connects the two AI features: the chatbot learns a listener's taste, and the recommender uses it.
- **Why:** serverless, fast key lookups, and close to free at our traffic.

### AWS IAM
- Each Lambda has its own role with **only** the actions it needs:
  - Chatbot Lambda: `dynamodb:GetItem` and `dynamodb:PutItem` on `Profiles`, and `bedrock:InvokeModel` on Claude Haiku 4.5 only.
  - Prompt Lambda: `dynamodb:GetItem` on `Profiles` (it can read profiles but never change them), plus Bedrock access for the knowledge base and model.
- **Why:** least privilege. A problem in one function can't touch data or services it doesn't use.

### Amazon CloudWatch Logs
- Each Lambda writes to its own log group.
- The Lambdas log **error codes and sizes only**, never users' chat messages, moods, or profiles.
- **Why:** troubleshooting without storing private data.

