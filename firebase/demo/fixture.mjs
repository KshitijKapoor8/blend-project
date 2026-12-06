import {readFileSync} from 'node:fs';
export const cafes = JSON.parse(readFileSync(new URL('./cafes.json', import.meta.url), 'utf8'));
export const categories = ['product','vibe','service','seating','location'];
export const defaultWeights = [40,25,15,10,10];
export const people = [
  {key:'kshitij',name:'Kshitij',count:31,bio:'Espresso first. Always looking for a new roaster and a good weekend coffee stop.',preferences:[55,15,15,5,10],location:[30.300,-97.740]},
  {key:'karnika',name:'Karnika',count:24,bio:'Slow mornings, iced lattes, and cafés where a catch-up turns into an afternoon.',preferences:[30,35,10,20,5],location:[30.260,-97.710]},
  {key:'aarav',name:'Aarav',count:21,bio:'Finding my next study spot, one flat white at a time.',preferences:[35,25,10,20,10],location:[30.280,-97.740]},
  {key:'pranav',name:'Pranav',count:18,bio:'Cold brew on weekdays. Trying somewhere new every weekend.',preferences:[40,15,20,10,15],location:[30.250,-97.770]}
];
// All opinions, visits, notes, and social activity below are fictional presentation fixtures.
// Café names, IDs, addresses, and coordinates are a MapKit snapshot, not invented venue data.
const rows = {
kshitij: `
4|55545|The espresso had a bright finish that I really liked. Friendly explanation of the beans; worth taking a little extra time over this one.
0|54434|Balanced flat white with a clean finish. I would happily stop in for the coffee again, though I wanted a little more room at the table.
9|54323|Cold brew was smooth and chocolatey. Better for a quick stop than the long laptop session I had planned.
10|54443|One of my favorite cups this month. A little lively for reading, but the espresso made the trip worthwhile.
11|53424|Loved the small milk drink. I was in and out quickly, which suited this visit more than staying to work.
22|53434|I liked the lighter roast in my espresso. Busy when I went, so next time I would try an earlier stop.
28|54444|Very consistent cappuccino and a warm welcome. Good middle ground when I want coffee and a seat.
26|54424|Excellent little espresso stop. I would return for the cup rather than plan on spreading out with a laptop.
19|54534|The filter coffee was the highlight. I appreciated getting a recommendation instead of just ordering my usual.
6|44434|A straightforward cappuccino done well. Pleasant visit, although I did not find my ideal reading seat.
8|45344|I enjoyed the coffee and stayed longer than planned. The setting was the memorable part of this stop.
1|44444|Reliable flat white and an easy place to meet a friend. Nothing I would change about this particular visit.
21|43434|Good espresso, but a bit rushed on my visit. I would try it again outside the morning rush.
27|44443|A solid cappuccino and plenty of time to enjoy it. A slightly longer trip for me, but a useful option up north.
29|54433|The espresso was worth seeking out. I would choose another spot if a long study session were the main goal.
16|43444|Nice iced latte, just a little milkier than my preference. Still a comfortable stop between errands.
32|44344|Pleasant afternoon coffee. The drink was good, although I have a few other favorites for espresso alone.
25|44443|Smooth coffee and kind service. A relaxed stop I would put back in the rotation.
30|43433|Enjoyed trying a different style from my usual order. Sweeter than I normally choose, so I would order differently next time.
31|34444|Easygoing visit and a good place to catch up. The coffee was fine; the overall comfort did more of the work for me.
37|43334|Good enough for a quick takeaway. My cup did not have the depth I was hoping for this time.
39|34334|I enjoyed the break more than the coffee itself. Would return with a friend rather than for an espresso tasting.
34|33424|Convenient while I was nearby. The latte was okay, but I would not make a separate trip for this order.
20|34434|A pleasant place to pause, though my drink was milder than I wanted. I would try something less milk-forward next time.
5|34343|The atmosphere worked better for me than the coffee. A good social stop rather than my first choice for a straight espresso.
17|34343|Fun afternoon with friends. I enjoyed staying here, but the drink was not the strongest part of my visit.
18|34343|Worth trying for a change of scenery. My coffee was decent, and I liked having room to settle in.
3|34453|Great for getting work done. I would happily study here even though the coffee is not my top pick.
14|33454|I got a lot of work done with a cold brew beside me. For this visit, comfort mattered more than the cup.
15|33344|A pleasant break between errands. The drink was fine, but I have had more memorable coffee elsewhere.
7|12223|Not my kind of latte, and I did not feel like staying. Far too sweet for me; I would choose a simpler drink next time.
`,
karnika: `
8|55544|The iced latte was smooth and the whole stop felt unhurried. I would come back for another catch-up with friends.
5|45454|Exactly the kind of relaxed afternoon I wanted. Enjoyed my iced coffee and had enough room to stay a while.
17|45444|A lovely place for a weekend meet-up. Good coffee, but getting to linger with friends was the best part.
18|45453|I settled in with an iced latte and a book. This visit worked especially well when I had time to slow down.
13|45444|Loved the feel of this stop. My latte was good, and I would choose it again for a low-key chat.
6|44444|An easy all-round choice for a coffee break. Nothing felt rushed and I liked my drink.
10|45434|Really enjoyed the coffee and atmosphere. I would come earlier next time to improve my chances of a comfortable seat.
19|45434|The drink was lovely and the service felt thoughtful. Better for a shorter visit than spreading out my notes.
4|44543|Great coffee and a welcoming visit. A little more of an outing for me, so I would save it for a free morning.
3|35454|One of my better study sessions this month. The coffee was fine, and the space worked even better.
14|34454|I could settle into my work without feeling hurried. A dependable choice when I care most about a long study session.
23|34454|Comfortable place to read with a drink. Not my most exciting latte, but I would use it again for a quiet task.
33|34443|A useful afternoon work stop. I liked being able to stay, even though the coffee was not a new favorite.
31|35444|Really enjoyed catching up here. The atmosphere made this more memorable than the actual drink.
1|44444|A reliable latte and a comfortable meet-up. Easy to suggest when our group cannot agree on somewhere new.
21|43434|Good coffee, but this felt more like a quick stop on my visit. I would not pick it first for an entire afternoon.
27|44443|Pleasant place for a weekend coffee. The longer trip is the only reason it is not in my regular rotation.
20|34434|Liked the break and the setting. My latte was a bit mild for me, so I would change my order next time.
38|35434|I really enjoyed the atmosphere. The coffee was okay; I would come back with a friend and keep the order simple.
7|34334|I did not enjoy this very sweet drink or feel like staying. I would choose a completely different order next time.
0|42424|My cappuccino was good, but I did not feel like lingering. Better as a quick coffee stop for me.
9|32212|Good coffee, just not the comfortable afternoon I was looking for. I would get a takeaway here next time.
11|43424|Loved the cup, though I was hoping for more time to sit. A nice stop when I am already on the move.
22|42424|The espresso was interesting, but I wanted a cozier place for a long chat. I would return for a shorter visit.
`,
aarav: `
9|54433|Really good flat white with a little brightness at the end. I would come back for the coffee, but keep the laptop session short.
3|44454|Got through an entire assignment with a cold brew. Comfortable enough to stay, with coffee I would order again.
14|43454|A productive afternoon with plenty of time to work. The drink was good; finding a comfortable seat mattered most today.
23|43454|This worked well for reading between classes. I liked being able to settle in without making it a big outing.
5|44444|An easy place to meet friends after finishing work. Enjoyed the cold brew and stayed longer than expected.
8|45434|Great vibe for a catch-up and a smooth iced latte. I would choose a different spot for a long solo study session.
10|55454|Excellent coffee and a good seat on this visit. One of the strongest all-round stops in my current rotation.
4|54543|The coffee was the highlight and I appreciated the recommendation. Not my closest stop, but worth planning around.
1|44444|Consistently good flat white and a straightforward meet-up spot. A safe choice when I do not want to experiment.
6|44444|Nice cappuccino and a comfortable break from working at home. I would happily return on a free afternoon.
13|44444|A pleasant latte and just the pace I wanted for reading. This one goes on my list for a return visit.
18|35453|Very good for staying a while with notes. The atmosphere and seating stood out more than the coffee for me.
33|34443|A useful study stop, although my drink was not especially memorable. I would return when getting work done is the priority.
31|34444|Comfortable place to talk through a group project. The coffee did its job without being the main attraction.
28|54434|A really good cappuccino. I would come back for the drink even if I only had time for takeaway.
16|43444|Good iced latte and an easy afternoon stop. A little milkier than I usually like, so next time I would try a smaller drink.
20|34334|Enjoyed the break, but wanted a little more coffee flavor in my drink. Worth another try with a different order.
7|12223|Far too sweet for my usual coffee order. This visit did not suit a study session either; I would pick a different order and time.
36|22223|Convenient while I was nearby, but not a favorite study stop. My latte was okay and I did not stay long.
24|34333|I wanted to try a different style of coffee. Enjoyed the change, but I would order something less sweet next time.
12|35443|Lovely atmosphere for an afternoon chat. I liked the visit more than the drink, so I would keep my next order simple.
`,
pranav: `
2|44454|Good cold brew and a comfortable spot to work through some notes. I would return when I need to get out of the house.
0|54534|The flat white was excellent and service was warm. A very good short stop before heading downtown.
9|54423|Loved the coffee, but I would take it to go on my next visit. Not the long work session I had in mind.
4|54543|Great cup and a thoughtful recommendation. I would make time for this again on a weekend morning.
22|54434|Enjoyed the espresso and the quick, friendly visit. I would be happy to stop here again between errands.
11|53424|A strong coffee stop when I am short on time. I would not plan to do much laptop work on this visit.
21|44444|Reliable iced coffee and an easy stop close to my route. Good choice for an uncomplicated meet-up.
1|44443|A solid flat white and friendly service. Slightly less convenient for me, but I enjoyed the visit.
6|44444|Everything worked well for an afternoon break. I would happily repeat the same order.
8|45344|Enjoyed the relaxed setting and my drink. A better choice for catching up than rushing between commitments.
10|54433|Very good coffee and a warm welcome. I would come back for a short visit rather than a long session.
5|34343|A fun place to meet friends, though my coffee was only okay. I would still return for the atmosphere.
19|54533|Really enjoyed the coffee and the recommendation. I would make another short stop just to try a different bean.
28|54434|Good espresso and a smooth visit. A little out of my way, but the cup was worth it.
14|33444|Useful for getting work done. The cold brew was fine, although it would not be my first pick for coffee alone.
17|34343|Good afternoon with friends. The overall visit was stronger than the drink I ordered.
7|12223|Much too sweet for my taste, and I did not feel like staying. I would choose a simpler drink somewhere closer next time.
35|21223|A convenient quick stop, but this order did not really land for me. I would try another drink before making it a regular.
`
};
export const reviews = people.flatMap(person => rows[person.key].trim().split('\n').map((line,index) => {
  const [key,stars,note] = line.split('|');
  return {person:person.key,cafe:Number(key),ratings:Object.fromEntries(categories.map((category,i)=>[category,Number(stars[i])])),note,index};
}));
export function score(stars,weights=defaultWeights) {
  const known=categories.filter(key=>stars[key]>0);
  return known.reduce((sum,key)=>sum+stars[key]*weights[categories.indexOf(key)],0)/known.reduce((sum,key)=>sum+weights[categories.indexOf(key)],0);
}
