---
layout: default
title: Projects
description: Security engineering projects including AWS infrastructure, SIEM deployment, and container security
---

<section class="posts">
	<article>
		<header>
			<span class="date">Current Project</span>
			<h2>AWS Security<br />
			Portfolio</h2>
		</header>
		<span class="image fit"><img src="{{ '/images/aws-architecture.svg' | relative_url }}" alt="AWS architecture: DNS, CloudFront and S3, the contact form through API Gateway, Lambda and SES, and the GitHub Actions security pipeline" /></span>
		<p>Security-focused AWS infrastructure with security headers, a TLS 1.2 minimum, automated security scanning, and CI/CD pipeline. Demonstrates Infrastructure as Code and DevSecOps practices.</p>
		<ul class="actions special">
			<li><a href="https://github.com/{{ site.author.github }}/aws-portfolio" class="button">View on GitHub</a></li>
		</ul>
		<ul class="tech-tags">
			<li>Terraform</li>
			<li>CloudFront</li>
			<li>GitHub Actions</li>
			<li>TFSec</li>
			<li>Checkov</li>
                        <li>Trivy</li>
                        <li>ZAP</li>
		</ul>
	</article>
	{% comment %}
	<article>
		<header>
			<span class="date">Security Engineering</span>
			<h2>CERN<br />
			Infrastructure</h2>
		</header>
		<span class="image fit"><img src="{{ '/images/pic03.jpg' | relative_url }}" alt="" /></span>
		<p>Implemented security controls and monitoring for large-scale research infrastructure. Focused on network security, threat detection, incident response, and compliance with international security standards.</p>
		<ul class="actions special">
			<li><a href="{{ '/about' | relative_url }}" class="button">Learn More</a></li>
		</ul>
		<ul class="tech-tags">
			<li>Network Security</li>
			<li>SIEM</li>
			<li>Threat Detection</li>
			<li>Compliance</li>
			<li>Incident Response</li>
		</ul>
	</article>
	{% endcomment %}
	<article>
		<header>
			<span class="date">Home Lab</span>
			<h2>Home SOC Lab<br />
                        &amp; SIEM</h2>
		</header>
		<span class="image fit"><img src="{{ '/images/overall_infrastructure_architecture_with_resources.svg' | relative_url }}" width="640" alt="Home SOC lab architecture: a Fedora desktop hosts Security Onion and an IDH honeypot VM, a MacBook sends Elastic Agent telemetry, and a WireGuard hub links the machines. Planned items are marked." /></span>
		<p>Home detection lab running Security Onion on a Fedora desktop, with an IDH honeypot VM and endpoint telemetry sent by an Elastic Agent from a MacBook. A WireGuard hub-and-spoke VPN, built with Terraform and Ansible, links the machines. Planned next: an isolated sniffing network, Wazuh, SOAR with Shuffle and malware-analysis tooling.</p>
		<ul class="tech-tags">
                        <li>Security Onion</li>
                        <li>Elastic Agent</li>
                        <li>WireGuard</li>
                        <li>Terraform</li>
                        <li>Ansible</li>
                </ul>
	</article>
	<article>
		<header>
			<span class="date">Security Automation</span>
			<h2>Pentesting<br />
			Scanner</h2>
		</header>
		<span class="image fit"><img src="{{ '/images/scanner.jpg' | relative_url }}" alt="Sample output from the automated pentesting scanner" /></span>
		<p>Automated security scanning tool combining multiple open-source tools (Nuclei, httpx, Nmap) for vulnerability assessment. Containerized deployment with scheduled scans and HTML report generation.</p>
		<ul class="tech-tags">
			<li>Python</li>
			<li>Docker</li>
			<li>Nuclei</li>
			<li>Nmap</li>
			<li>HTML Reports</li>
		</ul>
	</article>
	<article>
		<header>
			<span class="date">Sales Engineering</span>
			<h2>Lead Outreach<br />
                        Pipeline</h2>
		</header>
		<span class="image fit"><img src="{{ '/images/lead_pipeline_architecture.png' | relative_url }}" width="640" alt="Lead outreach pipeline: an Apps Script watcher publishes new leads to Pub/Sub, which triggers a Python Cloud Function. It extracts the CV text and uses Gemini to write short email sections, then saves a Sheets log row, a Drive folder and three Gmail drafts for a human to review." /></span>
		<p>An education provider received inbound enrolment leads by email, and each one needed the same routine: read the CV, log the lead, and write follow-ups that felt personal but stayed within what the company could promise. I built a serverless pipeline to do the preparation and leave the decisions to the team.</p>
		<p><strong>What the team got.</strong> Every lead became a row in a shared Google Sheet with blank columns for follow-up dates, a Drive folder holding the CV and emails, and three multi-touch follow-up emails waiting as Gmail drafts, plus a personalised call script for the follow-up call. Nothing was sent automatically, so a person reviewed and decided on every message.</p>
		<p><strong>How it works.</strong> A daily Apps Script reads the lead emails, skips leads already logged, and publishes each new one to Pub/Sub. A Python Cloud Function extracts the CV text, then Gemini writes only the short personalised passages and the call script. The email passages go into fixed templates, drawing on approved programme facts, so the messaging stays predictable.</p>
		<p><strong>Lessons.</strong> Start from the team's workflow, not the technology. Check AI-suggested package versions, since assistants recommend outdated ones. AI model versions get retired: A Gemini model I first used was shut down, so I now check the current model list before each deployment. </p>
		<p><small>Security note: the pipeline passes untrusted CV text to an LLM. Fixed templates and human review limit the impact, but in hindsight I would secure it against the requirements in OWASP's <a href="https://github.com/OWASP/AISVS" target="_blank" rel="noopener">AI Security Verification Standard (AISVS)</a>, starting with input validation, output validation and tighter permissions.</small></p>
		<ul class="tech-tags">
                        <li>Python</li>
                        <li>Gemini API</li>
                        <li>Pub/Sub</li>
                        <li>Apps Script</li>
                        <li>Secret Manager</li>
                </ul>
	</article>
</section>
