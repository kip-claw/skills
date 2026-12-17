# Morning message checks

Illustrative only. Never reuse a sample headline, time or schedule as current information.

Office, moved gaggle, explicit no pegs and tomorrow’s publication:

☀️ Good morning from the Thomson Reuters Building at 3 Times Square. It is Tuesday, December 15. The news time is 9:42 a.m.  
📰 The top story on Chartbeat is ["Example headline"](https://www.reuters.com/example/)  
🗓️ I don't know of any pegs today.  
🪿 We gaggle at 1 p.m. Eastern. The story goes tomorrow morning.

Home, tentative peg, confirmed run:

☀️ Good morning from Studio 4D in moneymaking Manhattan. It is Wednesday, December 16. The news time is 8:05 a.m.  
📰 The top story on Chartbeat is ["Example headline"](https://www.reuters.com/example/)  
🗓️ I think we have an Ipsos poll today.  
🪿 We gaggle at 2 p.m. Eastern.  
🏃 I ran 10 km around Central Park.

Manual checks: travel replaces both home and office. “I can’t make it” does not cancel the gaggle. “No gaggle” removes the time. A wording correction keeps the lead. With no schedule input, use only the default gaggle without consulting a calendar. No run lookup should include column D.

Run from the skill directory:

- Offline: `python3 -B -m unittest discover -s scripts` (Python 3.11+, Click and Eastern time zone data).
- Live, read-only: `python3 -B scripts/lead.py` uses the configured Chartbeat skill wrapper. Expect two lines, no reader count, byline or trailing author information.
