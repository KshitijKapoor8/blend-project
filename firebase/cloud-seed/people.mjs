// Deterministic fake community for the live project: 50 people, 3-4 friends each, 5 ratings each,
// 5 ratings per café. Every run produces the same people, friendships and ratings.
import { readFileSync } from 'node:fs';

export const categories = ['product', 'vibe', 'service', 'seating', 'location'];
export const defaultWeights = { product: 0.40, vibe: 0.25, service: 0.15, seating: 0.10, location: 0.10 };
export const cafes = JSON.parse(readFileSync(new URL('./cafes.json', import.meta.url), 'utf8'));

const names = [
  'Maya Chen', 'Jordan Ellis', 'Priya Raman', 'Marcus Webb', 'Sofia Alvarez', 'Ethan Brooks', 'Aisha Thompson',
  'Daniel Park', 'Olivia Martinez', 'Noah Fischer', 'Hannah Kim', 'Lucas Romero', 'Grace Okafor', 'Ryan Patel',
  'Chloe Nguyen', 'Isaac Morgan', 'Leah Goldberg', 'Mateo Silva', 'Zoe Campbell', 'Arjun Mehta', 'Emily Sato',
  'Caleb Turner', 'Nadia Haddad', 'Owen Gallagher', 'Ava Robinson', 'Samuel Adeyemi', 'Lily Zhang', 'Gabriel Costa',
  'Megan O’Brien', 'Kevin Tran', 'Isabella Reyes', 'Tyler Jensen', 'Fatima Siddiqui', 'Nathan Cole', 'Elena Petrova',
  'Diego Herrera', 'Sarah Lindqvist', 'Jamal Washington', 'Ruby Chandler', 'Andrew Liu', 'Camila Torres',
  'Benjamin Wright', 'Anika Sharma', 'Miles Henderson', 'Julia Novak', 'Christopher Dunn', 'Mei Tanaka',
  'Alexander Ross', 'Valeria Castillo', 'Henry Whitaker'
];

const bios = [
  'Flat whites and a window seat, please.', 'Weekend café hopper around East Austin.',
  'Cold brew loyalist. Will drive across town for good beans.', 'Studying for exams one latte at a time.',
  'Always hunting for the quietest corner table.', 'Pour-over nerd and amateur home roaster.',
  'Remote worker looking for good Wi-Fi and better espresso.', 'Oat milk cortado, every single time.',
  'Coffee dates and long catch-ups.', 'Morning runs end at the nearest café.'
];

// Small seeded random generator, so every run is identical.
function random(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state * 1664525 + 1013904223) >>> 0;
    return state / 2 ** 32;
  };
}

export const people = names.map((name, index) => {
  const [first, ...rest] = name.replace('’', '').split(' ');
  const last = rest.join('');
  const username = `${first}_${last}`.toLowerCase().replace(/[^a-z0-9_]/g, '').slice(0, 30);
  return { index, name, username, email: `${username}@example.com`, bio: bios[index % bios.length] };
});

// Friendships: a ring (2 each), a pairing across the circle (3 each), and some extra links (4 for a few).
export const friendships = (() => {
  const pairs = new Set();
  const degree = Array(people.length).fill(0);
  const add = (a, b) => {
    const key = [Math.min(a, b), Math.max(a, b)].join('-');
    if (a === b || pairs.has(key) || degree[a] >= 4 || degree[b] >= 4) return;
    pairs.add(key);
    degree[a]++;
    degree[b]++;
  };
  for (let i = 0; i < people.length; i++) add(i, (i + 1) % people.length);
  for (let i = 0; i < people.length / 2; i++) add(i, i + people.length / 2);
  for (let i = 0; i < people.length; i += 3) add(i, (i + 7) % people.length);
  return [...pairs].map(key => key.split('-').map(Number));
})();

export const friendCount = index => friendships.filter(pair => pair.includes(index)).length;

// Ratings: person i rates cafés (i + 11k) mod 50 for k = 0..4, so each person rates 5 different
// cafés and each café gets exactly 5 ratings.
const openers = {
  product: ['The espresso was excellent', 'Really well-balanced pour-over', 'Great latte, smooth and not too sweet',
    'The cold brew was the highlight', 'Coffee here is consistently strong'],
  vibe: ['Such a relaxed atmosphere', 'Great music and a calm crowd', 'Loved the vibe on a weekday morning',
    'Bright, cozy space with lots of plants', 'Feels like a neighborhood living room'],
  service: ['The baristas were super friendly', 'Fast service even with a line', 'Staff gave a great recommendation',
    'Really welcoming team'],
  seating: ['Plenty of seats and outlets', 'Easy to find a table to work at', 'Comfortable chairs and big tables',
    'Lots of room to spread out'],
  location: ['Super convenient spot', 'Easy parking and close to campus', 'Perfect stop on the way to work',
    'Great location for meeting friends']
};
const closers = {
  product: ['but the drinks were just okay.', 'though my latte was a bit watery.', 'but the coffee could be stronger.'],
  vibe: ['but it gets loud in the afternoon.', 'though it felt a little crowded.', 'but the music was too loud for me.'],
  service: ['but the wait was long.', 'though the line moved slowly.', 'but service felt rushed.'],
  seating: ['but seating is limited.', 'though it was hard to find a table.', 'but not great for working.'],
  location: ['but parking is tough.', 'though it is a bit out of the way.', 'but it is hard to get to at rush hour.']
};

export function score(stars) {
  const known = categories.filter(c => stars[c] > 0);
  const total = known.reduce((sum, c) => sum + defaultWeights[c], 0);
  return Math.round(known.reduce((sum, c) => sum + stars[c] * defaultWeights[c], 0) / total * 10) / 10;
}

export const ratings = (() => {
  const rand = random(2026);
  // Each café has its own strengths, so its five ratings broadly agree.
  const quality = cafes.map(() => Object.fromEntries(categories.map(c => [c, 2.6 + rand() * 2.2])));
  const bias = people.map(() => (rand() - 0.5) * 0.8);
  const now = Date.now();
  const list = [];
  for (const person of people) {
    for (let k = 0; k < 5; k++) {
      const cafeIndex = (person.index + 11 * k) % cafes.length;
      const cafe = cafes[cafeIndex];
      const stars = Object.fromEntries(categories.map(c => {
        const value = Math.round(quality[cafeIndex][c] + bias[person.index] + (rand() - 0.5) * 1.6);
        return [c, Math.min(5, Math.max(1, value))];
      }));
      const sorted = [...categories].sort((a, b) => stars[b] - stars[a]);
      const best = sorted[0], worst = sorted[4];
      let comment = '';
      if (rand() < 0.75) {
        const open = openers[best][Math.floor(rand() * openers[best].length)];
        comment = stars[worst] <= 3
          ? `${open}, ${closers[worst][Math.floor(rand() * closers[worst].length)]}`
          : `${open}. Would come back.`;
      }
      // Spread over the last ~75 days, newest first for lower k.
      const daysAgo = k * 14 + rand() * 12 + 0.2;
      list.push({ person: person.index, cafe, stars, score: score(stars), comment,
        date: new Date(now - daysAgo * 86400000) });
    }
  }
  return list;
})();
