Every now and then i read things in websites on my browser that sound
interesting and i want to quickly note down. I've tried using several
apps that bookmark pages and clip take notes, but neither seems to 
fit my workflow: some are either too complicated and noisy, other are
too simple and missing features i need.

I've decided to create my own application that allows users to clip
and save content (text, images, etc) directly from their web browser
so they can retrieve it later. I imagine the user experience as follows:
1. User browsers the internet and finds something interested they want
   to keep.
2. Using a browser extension, they highlight or select the content and
   then clip it, optionally labelling it to help with categorization 
   and retrieval later.
3. Once clipped, the content is sent to a backend service that stores
   it and index it for easy retrieval, along with metadata regarding
   the source (i.e. url, host, date retrieved, etc).
4. The app, offers a user-friendly web application that users can use
   to search for, read and manage their web clippings.

As a first step, i would like to create a PoC that has minimal features
that explores the overall product and design. What i need for the
first iteration are the following features:
- A user must be able to register and login in the wen app.
- A user must be able to use a chrome browser that clips text - ONLY
  text for the PoC - and save it in the web app.
- A user can see and delete their clippings in the web app - no search,
  no labelling not anything more elaborate that that. These will follow
  in subsequent requests.

