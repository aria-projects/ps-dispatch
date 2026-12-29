type Translate = (key: string, ...args: any[]) => string;

function clock(date: Date) {
  return `${date.getHours()}:${String(date.getMinutes()).padStart(2, '0')}`;
}

export function timeAgo(dateParam: any, t: Translate): string {
  if (!dateParam) return '';

  const date = typeof dateParam === 'object' ? dateParam : new Date(dateParam);
  if (isNaN(date.getTime())) return '';

  const today = new Date();
  const yesterday = new Date(today.getTime() - 86400000);
  const seconds = Math.round((today.getTime() - date.getTime()) / 1000);
  const minutes = Math.round(seconds / 60);

  if (seconds < 5) return t('ui_time_now');
  if (seconds < 60) return t('ui_time_seconds', seconds);
  if (seconds < 90) return t('ui_time_a_minute');
  if (minutes < 60) return t('ui_time_minutes', minutes);
  if (today.toDateString() === date.toDateString()) return t('ui_time_today', clock(date));
  if (yesterday.toDateString() === date.toDateString()) return t('ui_time_yesterday', clock(date));
  return `${date.getFullYear()}/${date.getMonth() + 1}/${date.getDate()} ${clock(date)}`;
}
