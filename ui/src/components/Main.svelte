<script>
  import { afterUpdate, onDestroy } from 'svelte';
  import Plate from './Plate.svelte';
  import { DISPATCH, removeDispatch, RESPOND_KEYBIND, MAX_VISIBLE_ALERTS, ALERT_POSITION, MAP_IMAGE, THUMBS_ENABLED, COMPACT_ALERTS, ALERT_DURATION, REDUCED_MOTION, UI_SCALE, BACKEND, MONITORING, t } from '@store/stores';
  import { fly } from 'svelte/transition';
  import { flip } from 'svelte/animate';
  import { DUR, EASE_OUT, edgeFor, signalIn, signalOut } from '@utils/motion';
  import { timeAgo } from '@utils/timeAgo';
  import MapThumb from './MapThumb.svelte';

  let notifications = [];

  DISPATCH.subscribe(value => {
    notifications = value || [];
  });

  function removeNotification(id) {
    removeDispatch(id);
  }

  // One expiry timer per call id; merged repeats (bumped ×count) reset it so
  // the refreshed card stays for its full duration again.
  const expiry = new Map(); // id -> { handle, rev }
  afterUpdate(() => {
    const seen = new Set();
    for (const { data, timer } of notifications) {
      seen.add(data.id);
      const rev = data.count || 1;
      const existing = expiry.get(data.id);
      if (existing && existing.rev === rev) continue;
      if (existing) clearTimeout(existing.handle);
      // Personal multiplier on Config.AlertTime (settings modal).
      const shown = Math.max(1000, timer * ($ALERT_DURATION || 1));
      expiry.set(data.id, {
        rev,
        handle: setTimeout(() => { expiry.delete(data.id); removeNotification(data.id); }, shown),
      });
    }
    for (const [id, e] of expiry) {
      if (!seen.has(id)) { clearTimeout(e.handle); expiry.delete(id); }
    }
  });
  onDestroy(() => { for (const [, e] of expiry) clearTimeout(e.handle); });

  // ── Placement (Config.AlertPosition) ───────────────────────────────────────
  $: [vPos, hPos] = ($ALERT_POSITION || 'top-right').split('-');
  $: wrapClasses = {
    top: 'items-start', center: 'items-center', bottom: 'items-end',
  }[vPos] + ' ' + {
    left: 'justify-start', center: 'justify-center', right: 'justify-end',
  }[hPos];
  // Entrance flies in from the nearest screen edge; the exit deliberately
  // does NOT mirror it — sliding back out reads as "undo", while a short
  // fade-and-shrink reads as "handled".
  // Which screen edge the stack is docked to — drives the wipe direction so
  // alerts always open inward from the nearest edge.
  $: alertEdge = edgeFor(vPos, hPos);

  $: ordered = notifications.slice().reverse(); // newest first
  $: capped = ordered.slice(0, $MAX_VISIBLE_ALERTS || 4);
  $: visible = vPos === 'bottom' ? capped.slice().reverse() : capped;
  $: hiddenCount = Math.max(0, ordered.length - capped.length);
  $: newestId = ordered.length ? ordered[0].data.id : null;

  // ── Field helpers ──────────────────────────────────────────────────────────
  function fmtDistance(m) {
    if (m == null) return null;
    return m < 1000 ? `${m} m` : `${(m / 1000).toFixed(1)} km`;
  }

  // Same tables as the menu row: a shape reads faster than a word.
  const WEAPON_ICON = {
    pistol: 'fa-gun', smg: 'fa-gun', rifle: 'fa-crosshairs',
    shotgun: 'fa-gun', sniper: 'fa-crosshairs', heavy: 'fa-burst',
    taser: 'fa-bolt',
  };

  // The person line only shows what the caller actually revealed.
  function personLine(d) {
    return [d.name, d.number].filter(Boolean);
  }

  function vehicleBadges(d, translate) {
    const out = [];
    if (d.color) out.push(d.color);
    if (d.class) out.push(d.class);
    if (d.doors) out.push(translate('ui_doors', d.doors));
    return out;
  }
</script>

<div class="w-screen h-screen flex {wrapClasses} pointer-events-none p-[16px]" style="transform:scale({$UI_SCALE});transform-origin:{$ALERT_POSITION.includes('left') ? 'left' : 'right'} top;">
  <div class="flex flex-col gap-[7px] {hPos === 'right' ? 'items-end' : hPos === 'left' ? 'items-start' : 'items-center'}">
    {#if $MONITORING}
      <p class="pd-monitor"><i class="fas fa-eye"></i>{$t('ui_monitoring')}</p>
    {/if}
    {#if hiddenCount > 0 && vPos === 'top'}
      <p class="pd-more" transition:fly={{ y: -6, duration: DUR.fast, easing: EASE_OUT }}>{$t('ui_more_alerts', hiddenCount)}</p>
    {/if}

    {#each visible as dispatch (dispatch.data.id)}
      <div
        class="pd-panel pd-alert pd-card w-[340px] {(dispatch.data.priority ?? 3) <= 1 ? 'pd-card--urgent pd-alert--urgent' : ''} {(dispatch.data.priority ?? 3) <= 0 ? ($REDUCED_MOTION ? 'pd-panel--critical pd-no-pulse' : 'pd-panel--critical') : ''} {dispatch.data.responded ? ' pd-panel--responded' : ''} relative"
        in:signalIn={{ edge: alertEdge, priority: (dispatch.data.priority ?? 3) <= 1, duration: $REDUCED_MOTION ? 0 : DUR.alertIn }}
        out:signalOut={{ edge: alertEdge, duration: $REDUCED_MOTION ? 0 : DUR.alertOut }}
        animate:flip={{ duration: $REDUCED_MOTION ? 0 : DUR.base, easing: EASE_OUT }}
      >
        <!-- Header: number, code, what happened. Colours carry meaning and are fixed. -->
        <div class="pd-card-head">
          <!-- Targeted answers have negative ids: there is no ticket to number. -->
          {#if dispatch.data.id > 0}<span class="pd-pill pd-pill--number">#{dispatch.data.id}</span>{/if}
          <span class="pd-pill {(dispatch.data.priority ?? 3) <= 1 ? 'pd-pill--urgent' : 'pd-pill--normal'}">{dispatch.data.code}</span>
          <span class="pd-card-title">{dispatch.data.message}</span>
          <i class="{dispatch.data.icon} pd-card-icon"></i>
        </div>

        {#if (dispatch.data.priority ?? 3) <= 0 || (dispatch.data.count || 1) > 1 || dispatch.data.escalated || dispatch.data.hotspot}
          <div class="pd-tagrow">
            {#if (dispatch.data.priority ?? 3) <= 0}
              <span class="pd-badge pd-badge--critical">{$t('ui_critical')}</span>
            {/if}
            {#if (dispatch.data.count || 1) > 1}
              <span class="pd-badge pd-badge--red">{$t('ui_reports', dispatch.data.count)}</span>
            {/if}
            {#if dispatch.data.escalated}
              <span class="pd-badge pd-badge--red"><i class="fas fa-arrow-up mr-[3px]"></i>{$t('ui_escalated')}</span>
            {/if}
            {#if dispatch.data.hotspot}
              <span class="pd-badge pd-badge--purple"><i class="fas fa-fire mr-[3px]"></i>{$t('ui_on_this_street', dispatch.data.hotspot)}</span>
            {/if}
          </div>
        {/if}

        <div class="pd-card-body">
          {#if $MAP_IMAGE && !$BACKEND && $THUMBS_ENABLED && !$COMPACT_ALERTS && !dispatch.data.footer}
            <MapThumb coords={dispatch.data.displayCoords || dispatch.data.coords} radius={dispatch.data.mapRadius || 0} priority={dispatch.data.priority} src={$MAP_IMAGE} />
          {/if}

          <div class="pd-line">
            <i class="far fa-clock"></i><span>{timeAgo(dispatch.data.time, $t)}</span>
          </div>

          {#if personLine(dispatch.data).length || dispatch.data.callsign}
            <div class="pd-line">
              <i class="fas fa-user"></i>
              {#if dispatch.data.callsign}<span class="pd-badge pd-mono">{dispatch.data.callsign}</span>{/if}
              <span>{personLine(dispatch.data).join(' · ')}</span>
            </div>
          {/if}

          {#if !dispatch.data.footer && (dispatch.data.street || dispatch.data.distance != null || dispatch.data.heading)}
            <div class="pd-line">
              <i class="fas fa-location-dot"></i>
              <span>{dispatch.data.street || $t('ui_unknown_location')}</span>
              {#if dispatch.data.distance != null}<span class="pd-dist">{fmtDistance(dispatch.data.distance)}</span>{/if}
              {#if dispatch.data.heading}<span class="pd-badge pd-badge--blue">{dispatch.data.heading}</span>{/if}
            </div>
          {/if}

          {#if dispatch.data.gender}
            <div class="pd-line">
              <i class="fas fa-venus-mars"></i><span>{dispatch.data.gender}</span>
            </div>
          {/if}

          {#if !$COMPACT_ALERTS && (dispatch.data.vehicle || dispatch.data.plate)}
            <div class="pd-line">
              <i class="fas fa-car"></i>
              <span>{dispatch.data.vehicle || $t('ui_unknown_vehicle')}</span>
              {#if dispatch.data.plate}<Plate plate={dispatch.data.plate} index={dispatch.data.plateIndex} />{/if}
              {#each vehicleBadges(dispatch.data, $t) as b}<span class="pd-badge">{b}</span>{/each}
            </div>
          {/if}

          {#if !$COMPACT_ALERTS && (dispatch.data.weapon || dispatch.data.automaticGunFire)}
            <div class="pd-line">
              <i class="fas {WEAPON_ICON[dispatch.data.weaponClass] || 'fa-gun'}"></i>
              <span>{WEAPON_ICON[dispatch.data.weaponClass] ? $t(`ui_weapon_${dispatch.data.weaponClass}`) : dispatch.data.weapon || $t('ui_shots_fired')}</span>
              {#if dispatch.data.weapon && WEAPON_ICON[dispatch.data.weaponClass]}<span class="pd-weap-model">{dispatch.data.weapon}</span>{/if}
              {#if dispatch.data.automaticGunFire}<span class="pd-badge pd-badge--red">{$t('ui_automatic')}</span>{/if}
            </div>
          {/if}

          {#if dispatch.data.information}
            <div class="pd-note">{dispatch.data.information}</div>
          {/if}

          {#if dispatch.data.dispatchNote}
            <div class="pd-note pd-note--dispatch">{dispatch.data.dispatchNote}</div>
          {/if}

          <!-- Live responder count: fed by the server's unitCount broadcasts -->
          {#if (dispatch.data.unitCount || 0) > 0}
            <div class="pd-line pd-line--units">
              <i class="fas fa-user-group"></i><span>{$t('ui_responding_count', dispatch.data.unitCount)}</span>
            </div>
          {/if}

          {#if dispatch.data.footer}
            <!-- Alerts that are an ANSWER rather than a job (plate checks,
                 record lookups) supply their own footer. -->
            <div class="pd-assigned {dispatch.data.footer.tone === 'alert' ? 'pd-assigned--alert' : ''}">
              <i class={dispatch.data.footer.icon || 'fas fa-database'}></i>
              <span>{dispatch.data.footer.text}</span>
              {#if dispatch.data.footer.sub}<span class="pd-assigned-sub">{dispatch.data.footer.sub}</span>{/if}
            </div>
          {:else if dispatch.data.assigned}
            <div class="pd-assigned">
              <i class="fas fa-headset"></i>
              <span>{$t('ui_assigned')}</span>
              <span class="pd-assigned-sub"><i class="fas fa-location-arrow"></i> {$t('ui_assigned_waypoint')}</span>
            </div>
          {:else if dispatch.data.full}
            <div class="pd-card-foot"><span class="pd-pill pd-pill--full">{$t('ui_full')}</span></div>
          {:else if dispatch.data.id === newestId && !dispatch.data.responded && !$MONITORING}
            <div class="pd-card-foot"><span class="pd-kbd">{$RESPOND_KEYBIND}</span><span>{$t('ui_respond')}</span></div>
          {/if}
        </div>

        {#key dispatch.data.count}
          <div class="pd-toast-timer" style="--dur:{Math.max(1000, dispatch.timer * ($ALERT_DURATION || 1))}ms"></div>
        {/key}
      </div>
    {/each}

    {#if hiddenCount > 0 && vPos !== 'top'}
      <p class="pd-more" transition:fly={{ y: 6, duration: DUR.fast, easing: EASE_OUT }}>{$t('ui_more_alerts', hiddenCount)}</p>
    {/if}
  </div>
</div>
