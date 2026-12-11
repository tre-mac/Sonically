## HOW THE APP WORKS

https://github.com/user-attachments/assets/caaf209e-dbfc-4dd5-bf90-06eae5e33090

### How Sonically personalizes recommendations

1. **The listener chats with Timmy's Space.**
   The AI chatbot (Claude Haiku 4.5 on Amazon Bedrock) asks one short question at a time about the listener's music taste: their favorite genres and artists, what they play while studying or at the gym, whether they like laid-back or high-energy music, and what they skip. It asks at most 10 questions, and it turns the answers into a structured **taste profile** (genres, artists, energy level, listening contexts, and things to avoid).

2. **Every answer updates the profile in DynamoDB.**
   After each message, not just at the end, the Chatbot Lambda saves the updated profile to the `Profiles` table, keyed by the listener's anonymous user ID. Only the profile is stored, never the chat messages themselves, which keeps conversations private while still remembering the listener's taste.

<img width="1440" height="130" alt="Screenshot 2026-12-08 at 2 48 33 PM" src="https://github.com/user-attachments/assets/1f6d91a7-b8e6-4c1e-9341-4a3ff4677723" />
<img width="1440" height="130" alt="Screenshot 2026-12-08 at 2 47 37 PM" src="https://github.com/user-attachments/assets/a36abf94-300f-462d-914a-31b0bc772659" />


4. **The song recommender reads that profile to personalize results.**
   When the listener searches a mood (like "hyped for the gym"), the Prompt Lambda looks up their profile in the same `Profiles` table. It combines the mood and the profile to estimate target **valence** (how positive a song sounds) and **energy** (how intense it feels), then searches the song knowledge base, ranks songs by how close they are to those targets, and has the AI pick the best fits. Each recommendation explains why it was chosen, connecting the song to the listener's mood and to what they told the chatbot.

**The result:** the more a listener chats, the more personal their recommendations get. And because the profile lives in DynamoDB, not just the browser, the two AI features share one memory of each listener.
