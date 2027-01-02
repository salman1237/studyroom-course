# Admission Aid: privacy policy (draft, F066)

**Status: draft.** Facts below are checked against the code on 2026-12-25, and on 2027-01-01 for
accounts (Data_Model.md, API_Design.md, D-061, D-066, D-090). Before it is published, the human fills in the placeholders and confirms who publishes the app:
`{{OPERATOR}}` (the company or person that publishes the app on Google Play), `{{CONTACT_EMAIL}}` (a privacy contact
that someone reads), `{{EFFECTIVE_DATE}}`, `{{LOG_DAYS}}` (how long server logs are kept, D-066), `{{SENTRY_DAYS}}`
(the Sentry project's retention, F062) and `{{ACCOUNT_DAYS}}` (how soon Campus365 deletes an account, Q-51). A change to what the app collects changes this file in the
same commit. Email deletion requests are handled with the runbook in `play_console_checklist.md` §7. The Bangla is
drafted by an agent (PROGRESS.md "BN to review").

---

## English

**Admission Aid** is an admission-test practice app by `{{OPERATOR}}`, part of Campus365 StudyRoom.
Effective `{{EFFECTIVE_DATE}}`.

### What we collect and why
- **Your Campus365 account.** You sign in with your Campus365 account, or make one in the app. What you type for that
  (your name, username, email and password) goes from the app only to Campus365 and is never stored by us. Our server
  receives your email and password in one case only: when you ask for your account to be deleted on our web page. It
  passes them to Campus365 once, to check that the account is yours, and does not keep them. If you choose "Continue with
  Google", you sign in on Google's page in your browser, and Google gives Campus365 your name and email; we get neither. The app keeps the
  sign-in token Campus365 gives it in the phone's secure storage. Our server receives that token with each request,
  asks Campus365 who you are, and stores only your Campus365 user id and username, with when you were first and last
  seen.
- **Your practice.** The mock tests and drills you take: which paper, the answer you chose for each question, when
  you started and handed in, and your marks. For a ranked mock, the start time is recorded on our server when you
  start it. We use this to show your results, reviews and progress, and to re-mark an attempt when an answer key is
  corrected.
- **Practice from the question bank.** Which questions you answered, what you chose, and how long it took.
- **XP and the leaderboard.** What you earned for your practice. Everyone who signs in is on the leaderboard:
  other students see your username and your XP there, nothing else. You can leave the leaderboard at any time on its page; your XP then shows only to you.
- **Your choices in the app.** Your target, saved papers, language, colours and reminder times, so they are as you left them
  when you sign in again.
- **Questions you report.** When you report a question (for example a wrong answer key), we store the question, the
  reason you chose and the note you wrote, so our staff can check it.
- **Crash reports, only if you say yes.** The app asks you first and sends nothing until you agree. If you agree, a
  crash sends a technical report (the error and where in the code it happened, the app version and the Android
  version) to our crash-reporting service, Sentry. Reports never contain your name, email, phone number, sign-in
  token or answers. You can turn this off in Settings.

We do **not** collect your location, contacts, photos, files or phone number. There are no ads, no advertising ids
and no analytics. We do not sell or share your data with anyone for advertising.

### On your phone
Downloaded papers, the course list and the university guide are stored on the phone so they work offline. Your mocks,
drills, results and reviews are kept on the phone, and sent to our server when you are online, until you sign out or
delete your course data. Language, theme and how often to remind you are settings on this phone; the reminders are
created on the phone and are never sent anywhere. Signing out removes your sign-in token, your target and your mocks,
results and reviews from the phone (downloaded papers stay; they are public content).

### Who else is involved
- **Campus365** runs your account. When you sign in to this app, your account also joins the Admission Aid
  StudyRoom on Campus365, where its members can see you as a member; you can leave it there. Its own privacy policy applies to both.
- **Sentry** receives crash reports, only if you agreed.
- Our server runs on a rented server (VPS). Data travels encrypted (HTTPS).

### How long we keep it
- Your practice data and reported questions: while you use the app, so your progress and reviews stay available,
  until you delete them (below).
- Server logs: technical records (for example which attempt was stored, and a shortened hash of your user id, never
  your username or answers). Our service does not log IP addresses; the hosting's web proxy may log them. Logs
  are kept for `{{LOG_DAYS}}` days.
- While our server checks a sign-in, it keeps your user id and username in memory for up to one minute.
- When we delete your data on an email request, we keep a record that it was done: the date, how many attempts,
  reports and ranked mocks were deleted, and a shortened hash of your user id (never your username or email).
- A request to delete your account: your Campus365 user id and username until the account is deleted, then only the
  dates, a shortened hash of your user id and, if you used the app again after asking, how many attempts, reports and
  ranked mocks were deleted.
- Crash reports: kept by Sentry for `{{SENTRY_DAYS}}` days.

<a id="delete-your-data"></a>
### Delete your account or your data
- **Your account, in the app:** Settings → *Delete my account*. Your course data is deleted at once, on our server and on
  the phone, and Campus365 deletes the account itself within `{{ACCOUNT_DAYS}}` days. You can't use it anywhere in
  Campus365 after that.
- **Your account, without the app:** https://admissionaid.salmandev.io/delete-account does the same, except that it can't
  reach your phone: sign out in the app or uninstall it to remove what is kept there.
- **Only your course data, in the app:** Settings → *Delete my course data*. This deletes, on our server, every attempt you took (with your
  answers and any re-marking, ranked mocks included), your question-bank practice, your XP, the choices saved with your account, your reported questions and your user record, and deletes your
  mocks, results and progress from the phone. You stay signed in. It cannot be undone.
- **Only your course data, without the app:** email `{{CONTACT_EMAIL}}` from the email address of your Campus365 account, with the subject
  "Delete my Admission Aid data" and your Campus365 username. We check with Campus365 that the account is yours
  before deleting anything, then delete the same data within 30 days and reply when it is done.
- Deleting only your course data leaves your **Campus365 account** as it is.

### Children
The app is made for students preparing for university admission tests (usually 17 and older). It is not directed at
children under 13.

### Changes and contact
If this policy changes, we update this page and its date. Questions: `{{CONTACT_EMAIL}}`.

---

## বাংলা

**Admission Aid** হলো `{{OPERATOR}}`-এর একটি ভর্তি পরীক্ষার প্রস্তুতির অ্যাপ, Campus365 StudyRoom-এর অংশ।
কার্যকর: `{{EFFECTIVE_DATE}}`।

### আমরা কী সংগ্রহ করি এবং কেন
- **আপনার Campus365 অ্যাকাউন্ট।** আপনি Campus365 অ্যাকাউন্ট দিয়ে সাইন ইন করেন, বা অ্যাপেই একটা খোলেন। এর জন্য যা লেখেন
  (নাম, ইউজারনেম, ইমেইল ও পাসওয়ার্ড), অ্যাপ তা শুধু Campus365-এ পাঠায়, আমরা কখনো জমা রাখি না। আমাদের সার্ভার আপনার
  ইমেইল ও পাসওয়ার্ড পায় শুধু একটা ক্ষেত্রে: আমাদের ওয়েব পেজে অ্যাকাউন্ট মোছার অনুরোধ করলে। অ্যাকাউন্টটা আপনার কি না তা
  যাচাই করতে সেগুলো একবার Campus365-এ পাঠানো হয়, রাখা হয় না। "Google দিয়ে এগোও" বাছলে আপনি ব্রাউজারে Google-এর পেজে সাইন
  ইন করেন, আর Google আপনার নাম ও ইমেইল Campus365-কে দেয়; আমরা এর কোনোটাই পাই না। Campus365 যে
  সাইন-ইন টোকেন দেয়, অ্যাপ সেটি ফোনের সুরক্ষিত স্টোরেজে রাখে। আমাদের সার্ভার প্রতিটি অনুরোধে সেই টোকেন পায়, Campus365-এর
  কাছে জেনে নেয় আপনি কে, আর শুধু আপনার Campus365 ইউজার আইডি ও ইউজারনেম রাখে, সঙ্গে আপনি প্রথম ও শেষ কবে এসেছিলেন।
- **আপনার অনুশীলন।** আপনি যে মক টেস্ট ও ড্রিল দেন: কোন প্রশ্নপত্র, প্রতিটি প্রশ্নে আপনার বেছে নেওয়া উত্তর, কখন শুরু ও জমা
  দিয়েছেন, আর আপনার নম্বর। র‍্যাঙ্কড মক শুরু করলে শুরুর সময় তখনই আমাদের সার্ভারে লেখা হয়। এগুলো দিয়ে আমরা আপনার ফল,
  রিভিউ ও অগ্রগতি দেখাই, আর কোনো উত্তরমালা সংশোধন হলে আবার নম্বর দিই।
- **প্রশ্নব্যাংক থেকে অনুশীলন।** কোন প্রশ্নের উত্তর দিয়েছেন, কী বেছে নিয়েছেন, আর কত সময় লেগেছে।
- **অ্যাপে আপনার পছন্দ।** আপনার লক্ষ্য, সেভ করা প্রশ্নপত্র, ভাষা, রং আর রিমাইন্ডারের সময়, যাতে আবার সাইন ইন করলে সব আগের
  মতোই থাকে।
- **XP ও লিডারবোর্ড।** অনুশীলন করে আপনি যা অর্জন করেছেন। লিডারবোর্ডে অন্য শিক্ষার্থীরা শুধু আপনার ইউজারনেম আর XP
  দেখে, আর কিছু নয়। লিডারবোর্ডের পাতা থেকে যেকোনো সময় নিজেকে সরিয়ে নিতে পারেন; তখন আপনার XP শুধু আপনিই দেখবেন।
- **আপনি যে প্রশ্ন রিপোর্ট করেন।** কোনো প্রশ্ন রিপোর্ট করলে (যেমন ভুল উত্তর), আমরা প্রশ্নটি, আপনার বেছে নেওয়া কারণ ও
  আপনার লেখা নোট রাখি, যাতে আমাদের কর্মীরা যাচাই করতে পারেন।
- **ক্র্যাশ রিপোর্ট, শুধু আপনি রাজি হলে।** অ্যাপ আগে আপনাকে জিজ্ঞেস করে, রাজি না হওয়া পর্যন্ত কিছুই পাঠায় না। রাজি হলে,
  অ্যাপ ক্র্যাশ করলে একটি কারিগরি রিপোর্ট (ত্রুটি ও কোডের কোথায় হয়েছে, অ্যাপের ভার্সন ও Android ভার্সন) আমাদের
  ক্র্যাশ-রিপোর্টিং সেবা Sentry-তে যায়। রিপোর্টে কখনো আপনার নাম, ইমেইল, ফোন নম্বর, সাইন-ইন টোকেন বা উত্তর থাকে না।
  সেটিংস থেকে এটি বন্ধ করা যায়।

আমরা আপনার অবস্থান, কনট্যাক্ট, ছবি, ফাইল বা ফোন নম্বর সংগ্রহ করি **না**। কোনো বিজ্ঞাপন, বিজ্ঞাপন আইডি বা
অ্যানালিটিক্স নেই। বিজ্ঞাপনের জন্য আমরা আপনার তথ্য কারও কাছে বিক্রি বা শেয়ার করি না।

### আপনার ফোনে
ডাউনলোড করা প্রশ্নপত্র, কোর্সের তালিকা ও বিশ্ববিদ্যালয় গাইড ফোনে রাখা হয়, যাতে অফলাইনে চলে। আপনার মক, ড্রিল, ফল ও রিভিউ
ফোনে থাকে, আর অনলাইনে থাকলে আমাদের সার্ভারে পাঠানো হয়, যতক্ষণ না আপনি সাইন আউট করেন বা কোর্সের তথ্য মুছে ফেলেন। ভাষা,
থিম ও কতক্ষণ পর পর রিমাইন্ডার আসবে, তা এই ফোনের সেটিং; রিমাইন্ডার ফোনেই তৈরি হয়, কোথাও পাঠানো হয় না। সাইন আউট করলে আপনার
সাইন-ইন টোকেন, লক্ষ্য, আর মক, ফল ও রিভিউ ফোন থেকে মুছে যায় (ডাউনলোড করা প্রশ্নপত্র থাকে, সেগুলো সবার জন্য উন্মুক্ত)।

### আর কারা যুক্ত
- **Campus365** আপনার অ্যাকাউন্ট চালায়। এই অ্যাপে সাইন ইন করলে আপনি Campus365-এর Admission Aid StudyRoom-এও যোগ দেন,
  সেখানকার সদস্যরা আপনাকে সদস্য হিসেবে দেখতে পায়; চাইলে সেখান থেকে বেরিয়ে যেতে পারেন। দুটোর ক্ষেত্রেই তাদের নিজস্ব গোপনীয়তা
  নীতি প্রযোজ্য।
- **Sentry** ক্র্যাশ রিপোর্ট পায়, শুধু আপনি রাজি হলে।
- আমাদের সার্ভার একটি ভাড়া করা সার্ভারে (VPS) চলে। তথ্য এনক্রিপ্ট হয়ে (HTTPS) আসা-যাওয়া করে।

### কতদিন রাখি
- আপনার অনুশীলনের তথ্য ও রিপোর্ট করা প্রশ্ন: আপনি অ্যাপ ব্যবহার করা পর্যন্ত, যাতে অগ্রগতি ও রিভিউ পাওয়া যায়, যতক্ষণ না
  আপনি মুছে ফেলেন (নিচে দেখুন)।
- সার্ভারের লগ: কারিগরি রেকর্ড (যেমন কোন পরীক্ষা জমা হলো, আর আপনার ইউজার আইডির একটি সংক্ষিপ্ত হ্যাশ; কখনো
  ইউজারনেম বা উত্তর নয়)। আমাদের সেবা আইপি ঠিকানা লগ করে না; হোস্টিংয়ের ওয়েব প্রক্সি করতে পারে। লগ `{{LOG_DAYS}}` দিন
  রাখা হয়।
- সাইন-ইন যাচাইয়ের সময় আমাদের সার্ভার আপনার ইউজার আইডি ও ইউজারনেম সর্বোচ্চ এক মিনিট মেমরিতে রাখে।
- ইমেইলে অনুরোধ পেয়ে আপনার তথ্য মুছলে আমরা মোছার একটি রেকর্ড রাখি: তারিখ, কতগুলো পরীক্ষা, রিপোর্ট ও র‍্যাঙ্কড মক মোছা
  হলো, আর আপনার ইউজার আইডির একটি সংক্ষিপ্ত হ্যাশ (কখনো ইউজারনেম বা ইমেইল নয়)।
- অ্যাকাউন্ট মোছার অনুরোধ: অ্যাকাউন্ট না মোছা পর্যন্ত আপনার Campus365 ইউজার আইডি ও ইউজারনেম, তারপর শুধু তারিখ, ইউজার
  আইডির একটি সংক্ষিপ্ত হ্যাশ আর, অনুরোধের পরেও অ্যাপ ব্যবহার করে থাকলে, কতগুলো পরীক্ষা, রিপোর্ট ও র‍্যাঙ্কড মক মোছা হলো।
- ক্র্যাশ রিপোর্ট: Sentry `{{SENTRY_DAYS}}` দিন রাখে।

### আপনার অ্যাকাউন্ট বা তথ্য মুছে ফেলুন
- **অ্যাকাউন্ট, অ্যাপ থেকে:** সেটিংস → *আমার অ্যাকাউন্ট মোছো*। আপনার কোর্সের তথ্য আমাদের সার্ভার ও ফোন থেকে সঙ্গে সঙ্গে
  মুছে যায়, আর `{{ACCOUNT_DAYS}}` দিনের মধ্যে Campus365 অ্যাকাউন্টটা মুছে দেয়। এরপর Campus365-এর কোথাও এটা ব্যবহার করা যাবে না।
- **অ্যাকাউন্ট, অ্যাপ ছাড়া:** https://admissionaid.salmandev.io/delete-account একই কাজ করে, তবে এটা আপনার ফোন পর্যন্ত
  পৌঁছায় না: ফোনে যা আছে তা মুছতে অ্যাপে সাইন আউট করুন বা অ্যাপটা আনইনস্টল করুন।
- **শুধু কোর্সের তথ্য, অ্যাপে:** সেটিংস → *আমার কোর্সের তথ্য মোছো*। এতে আমাদের সার্ভার থেকে আপনার দেওয়া সব পরীক্ষা (উত্তর ও
  পুনর্মূল্যায়নসহ, র‍্যাঙ্কড মকও), প্রশ্নব্যাংকের অনুশীলন, XP, অ্যাকাউন্টে রাখা পছন্দ, রিপোর্ট করা প্রশ্ন ও আপনার ইউজার রেকর্ড মুছে যায়, আর ফোন থেকেও আপনার মক, ফল ও অগ্রগতি
  মুছে যায়। আপনি সাইন ইন থাকবেন। এটি আর ফেরানো যায় না।
- **শুধু কোর্সের তথ্য, অ্যাপ ছাড়া:** আপনার Campus365 অ্যাকাউন্টের ইমেইল থেকে `{{CONTACT_EMAIL}}`-এ "Delete my Admission Aid data" বিষয়
  লিখে, আপনার Campus365 ইউজারনেমসহ ইমেইল করুন। কিছু মোছার আগে আমরা Campus365-এর কাছে যাচাই করি অ্যাকাউন্টটি আপনার কি
  না, তারপর ৩০ দিনের মধ্যে একই তথ্য মুছে দিই এবং শেষ হলে উত্তর দিই।
- শুধু কোর্সের তথ্য মুছলে আপনার **Campus365 অ্যাকাউন্ট** আগের মতোই থাকে।

### শিশু
অ্যাপটি বিশ্ববিদ্যালয় ভর্তি পরীক্ষার প্রস্তুতি নেওয়া শিক্ষার্থীদের জন্য (সাধারণত ১৭ বছর বা বেশি)। এটি ১৩ বছরের কম বয়সী
শিশুদের জন্য নয়।

### পরিবর্তন ও যোগাযোগ
এই নীতি বদলালে আমরা এই পাতা ও তারিখ হালনাগাদ করি। প্রশ্ন থাকলে: `{{CONTACT_EMAIL}}`।
