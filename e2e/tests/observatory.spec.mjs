import {test,expect} from '@playwright/test'

test('product pages fit mobile, tablet and desktop without horizontal scrolling',async({page})=>{
  for(const path of ['/','/tree','/chronicle','/guide','/lab','/busy','/no-such-page']){
    await page.goto(path);if(path==='/lab')await expect(page.locator('input[name=seed]')).toBeEnabled();else if(['/busy','/no-such-page'].includes(path))await expect(page.locator('h1')).toBeVisible();else await expect(page.locator('.phx-connected')).toBeVisible();
    for(const width of [360,390,768,1440,1920]){
      await page.setViewportSize({width,height:900});
      expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
    }
  }
});

test('watchlist survives reload and dossier links are shareable and keyboard accessible',async({page})=>{
  await page.goto('/');await expect(page.locator('.mind-card').first()).toBeVisible();
  const card=page.locator('.mind-card').first(),id=await card.getAttribute('id');
  await card.locator('.star-button').click();await expect(card.locator('.star-button')).toHaveAttribute('aria-pressed','true');
  await page.reload();await expect(page.locator(`#${id} .star-button`)).toHaveAttribute('aria-pressed','true');
  await page.locator(`#${id}`).locator('h3 a').click();await expect(page).toHaveURL(/mind=/);
  await expect(page.locator('#entity-detail')).toBeVisible();
  await page.keyboard.press('Tab');expect(await page.evaluate(()=>!!document.activeElement.closest('[role=dialog]'))).toBe(true);
  await page.keyboard.press('Escape');await expect(page.locator('#entity-detail')).toHaveCount(0);
});

test('a live energy update moves cards to their correct sorted DOM positions',async({page})=>{
  await page.goto('/');await expect(page.locator('.mind-card').last()).toBeVisible();
  const last=page.locator('.mind-card').last(),id=await last.getAttribute('id');
  const before=parseFloat(await last.locator('.energy-label strong').textContent());
  await last.locator('.energy-button').click();
  await expect(page.locator(`#${id} .energy-label strong`)).toHaveText(`${Math.min(before+20,100)}%`,{timeout:10_000});
  const energy=(await page.locator('.mind-card .energy-label strong').allTextContents()).map(parseFloat);
  expect(energy).toEqual([...energy].sort((a,b)=>b-a));
});

test('social network links and genealogy search lead to real dossiers',async({page})=>{
  await page.goto('/');await page.getByRole('button',{name:'Network',exact:true}).click();
  await expect(page.locator('.network-node').first()).toBeVisible();await page.locator('.network-node').first().click();await expect(page.locator('#entity-detail')).toBeVisible();
  await page.keyboard.press('Escape');await page.getByRole('link',{name:'Dynasties',exact:true}).click();
  await page.locator('#tree-search').fill('Aurelian');await expect(page.locator('.ancestry-row')).toHaveCount(1);
  await page.locator('.ancestry-row').getByRole('link',{name:'Aurelian',exact:true}).click();await expect(page.locator('#entity-detail')).toBeVisible();
});


test('dynasty summaries focus retained families and combine with genealogy filters',async({page},testInfo)=>{
  await page.goto('/tree');await expect(page.locator('.dynasty-card')).toHaveCount(3);
  await page.locator('.dynasty-card').first().getByRole('button',{name:'Show this family'}).click();
  await expect(page.locator('.family-focus')).toContainText('Showing the family');await expect(page.locator('.ancestry-row')).toHaveCount(1);
  await page.locator('#tree-search').fill('not-present');await expect(page.locator('.ancestry-row')).toHaveCount(0);
  await page.locator('#tree-search').fill('');await expect(page.locator('.ancestry-row')).toHaveCount(1);
  await page.getByRole('button',{name:'Show all families',exact:true}).click();await expect(page.locator('.family-focus')).toHaveCount(0);
  await expect(page.locator('.ancestry-row')).toHaveCount(8);
  await page.setViewportSize({width:360,height:900});expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
  await page.locator('.dynasty-overview').screenshot({path:testInfo.outputPath('dynasties-mobile.png')});
});

test('the pond opens a mind on tap, rearranges itself and stays still on request',async({page})=>{
  await page.emulateMedia({reducedMotion:'reduce'});
  await page.goto('/');await expect(page.locator('.phx-connected')).toBeVisible();const canvas=page.locator('#habitat canvas');await expect(canvas).toBeVisible();
  const picture=()=>canvas.evaluate(el=>el.toDataURL());
  // The first world update and the fonts may still be on their way; after that nothing moves.
  let still;await expect.poll(async()=>{const before=still;still=await picture();return before===still},{intervals:[1000]}).toBe(true);
  await page.waitForTimeout(2500);expect(await picture()).toBe(still);
  const temper=page.locator('[data-arrange=temper]');await temper.click();await expect(temper).toHaveAttribute('aria-pressed','true');await expect(page.locator('[data-arrange=roam]')).toHaveAttribute('aria-pressed','false');
  await expect.poll(picture).not.toBe(still);
  // In the temper arrangement the most aggressive mind is the rightmost one, so scan from there.
  const box=await canvas.boundingBox();let opened=false;
  for(let x=box.width-30;x>box.width/2&&!opened;x-=30)for(let y=80;y<box.height-90&&!opened;y+=30){
    await page.mouse.click(box.x+x,box.y+y);opened=page.url().includes('mind=')
  }
  await expect(page).toHaveURL(/mind=/);await expect(page.locator('#entity-detail')).toBeVisible();
});

test('predictions stay in the browser and can be reviewed',async({page})=>{
  await page.goto('/');await page.locator('.mind-card h3 a').first().click();
  const guess=page.locator('[data-guess=long]');await guess.click();await expect(guess).toHaveAttribute('aria-pressed','true');
  expect(await page.evaluate(()=>Object.keys(localStorage).some(key=>key.startsWith('evolving-minds:predictions')))).toBe(true);
  await page.reload();await expect(page.locator('[data-guess=long]')).toHaveAttribute('aria-pressed','true');
});

test('a mind can be saved as a picture',async({page})=>{
  await page.goto('/');await page.locator('.mind-card h3 a').first().click();
  const pending=page.waitForEvent('download');await page.getByRole('button',{name:'Save picture'}).click();const download=await pending;
  expect(download.suggestedFilename()).toMatch(/\.png$/);
});

test('the guide and the chronicle answer without leaving the page',async({page})=>{
  await page.goto('/guide');await expect(page.locator('.phx-connected')).toBeVisible();
  await page.locator('#meeting select').selectOption('attack');await page.locator('#meeting input[name="meeting[aggression]"]').fill('80');
  await expect(page.locator('#outcomes')).toContainText('always attacks');
  // Dragging a slider fires far more events than the server's budget allows.
  await page.locator('#meeting input[name="meeting[aggression]"]').evaluate(async el=>{for(let i=0;i<200;i++){el.value=i%100;el.dispatchEvent(new Event('input',{bubbles:true}));await new Promise(done=>setTimeout(done,5))}el.value=20;el.dispatchEvent(new Event('input',{bubbles:true}))});
  await expect(page.locator('#outcomes')).toContainText('runs away');await expect(page.locator('#flash-error')).toHaveCount(0);
  await page.goto('/chronicle');await expect(page.locator('.phx-connected')).toBeVisible();await page.getByRole('button',{name:'Last 7 days'}).click();await expect(page).toHaveURL(/range=week/);
});

test('followed minds survive a lost connection',async({page})=>{
  const sockets=[];await page.routeWebSocket(/\/live\/websocket/,socket=>{socket.connectToServer();sockets.push(socket)});
  const stored=()=>page.evaluate(()=>localStorage.getItem('evolving-minds:watchlist:v1'));
  await page.goto('/');await expect(page.locator('.phx-connected')).toBeVisible();
  const card=page.locator('.mind-card').first(),id=(await card.getAttribute('id')).replace('entity-','');
  await card.locator('.star-button').click();await expect.poll(stored).toBe(JSON.stringify([id]));
  await sockets[0].close();await expect.poll(()=>sockets.length,{timeout:15_000}).toBeGreaterThan(1);
  await expect(page.locator('.phx-connected')).toBeVisible();await page.waitForTimeout(500);
  await expect(page.locator(`#entity-${id} .star-button`)).toHaveAttribute('aria-pressed','true');expect(await stored()).toBe(JSON.stringify([id]));
  await page.locator(`#entity-${id} .star-button`).click();await expect.poll(stored).toBe('[]');
});
