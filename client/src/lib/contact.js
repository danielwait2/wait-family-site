// The family's public contact address, shown on the Contact and Privacy pages.
export const CONTACT_EMAIL = 'hello@thewaitfamily.com';

const numberFrom = (params, key) => {
  const value = params.get(key);
  return /^\d+$/.test(value || '') ? value : null;
};

// What a report link is about, such as /support?recipe=12&note=5. The iPhone
// app opens the same addresses.
export const reportFrom = (params) => {
  const recipe = numberFrom(params, 'recipe');
  const note = numberFrom(params, 'note');
  const story = numberFrom(params, 'story');
  if (recipe && note) return { label: `note ${note} on recipe ${recipe}`, path: `/recipes/${recipe}` };
  if (recipe) return { label: `recipe ${recipe}`, path: `/recipes/${recipe}` };
  if (story) return { label: `story ${story}`, path: '/family' };
  return null;
};

export const mailLink = (subject, body = '') =>
  `mailto:${CONTACT_EMAIL}?subject=${encodeURIComponent(subject)}${body ? `&body=${encodeURIComponent(body)}` : ''}`;
