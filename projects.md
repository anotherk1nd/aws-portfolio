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
		<span class="image fit"><img src="{{ '/images/overall_infrastructure_architecture_with_resources.svg' | relative_url }}" width="640" height="593" alt="Home SOC lab architecture: a Fedora desktop hosts Security Onion and an IDH honeypot VM, a MacBook sends Elastic Agent telemetry, and a WireGuard hub links the machines. Planned items are marked." /></span>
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
		<span class="image fit"><img src="{{ '/images/pic05.jpg' | relative_url }}" alt="" /></span>
		<p>Automated security scanning tool combining multiple open-source tools (Nuclei, httpx, Nmap) for vulnerability assessment. Containerized deployment with scheduled scans and HTML report generation.</p>
		<ul class="tech-tags">
			<li>Python</li>
			<li>Docker</li>
			<li>Nuclei</li>
			<li>Nmap</li>
			<li>Security Automation</li>
		</ul>
	</article>
</section>
