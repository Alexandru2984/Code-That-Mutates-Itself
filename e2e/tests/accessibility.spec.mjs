import {test,expect} from '@playwright/test'
import {AxeBuilder} from '@axe-core/playwright'
import fs from 'node:fs/promises'

test.use({httpCredentials:{username:'admin',password:'secret',origin:`http://127.0.0.1:${process.env.E2E_PORT||4003}`}})

// Scans only read the shared world, so they can run next to each other.
test.describe.configure({mode:'parallel'})

const lab=['/lab','/offline'],plain=['/busy','/no-such-page']

for(const path of ['/','/tree','/chronicle','/guide','/lab','/offline','/busy','/no-such-page','/admin/world']){
  test(`${path} passes automated accessibility checks in every state`,async({page},testInfo)=>{
    test.setTimeout(90_000)
    const reports=[],failures=[]
    const scan=async(width,state='default')=>{
      await page.setViewportSize({width,height:900})
      // Colors in the middle of a transition belong to no theme, so measure the settled page.
      await page.evaluate(()=>Promise.allSettled(document.getAnimations().filter(a=>a.effect?.getComputedTiming().endTime!==Infinity).map(a=>a.finished)))
      const result=await new AxeBuilder({page}).withTags(['wcag2a','wcag2aa','wcag21a','wcag21aa','wcag22aa']).analyze()
      reports.push({path,width,state,violations:result.violations,incomplete:result.incomplete})
      failures.push(...result.violations.map(rule=>({width,state,rule:rule.id,impact:rule.impact,targets:rule.nodes.map(node=>node.target)})))
    }
    await page.goto(path)
    if(lab.includes(path)){
      await expect(page.locator('input[name=seed]')).toBeEnabled();await page.locator('[data-missions]').evaluate(el=>el.open=true)
      await page.locator('[data-action=save]').click();await page.locator('[data-entry-action=compare]').first().click()
      await page.locator('[data-mission-start=common-ground]').click();await page.locator('[data-share-conditions]').click()
    }else if(plain.includes(path))await expect(page.locator('h1')).toBeVisible()
    else await expect(page.locator('.phx-connected')).toBeVisible()
    for(const width of [360,1440])await scan(width)
    await page.emulateMedia({colorScheme:'dark'});await scan(1440,'dark')
    if(path==='/'){
      for(const view of ['Network','Leaders']){
        const button=page.getByRole('button',{name:view,exact:true})
        // The color transition starts with the server's reply, so wait for that before scanning.
        await button.click();await expect(button).toHaveAttribute('aria-pressed','true');await scan(360,view)
      }
      await page.getByRole('button',{name:'Minds',exact:true}).click()
      await page.locator('.mind-card').first().locator('h3 a').click();await expect(page.locator('#entity-detail')).toBeVisible();await scan(360,'dark dossier')
      await page.emulateMedia({colorScheme:'light'});await scan(360,'dossier')
    }
    await fs.writeFile(testInfo.outputPath('accessibility.json'),JSON.stringify(reports,null,2))
    expect(failures).toEqual([])
  })
}
